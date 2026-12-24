#!/usr/bin/env bash
# Drives scripts/auto-update-agent.sh (the launchd agent's entry point) with a
# stub nix: propose first, then activate exactly the revision that was proposed,
# and never start either while the lid is closed on battery.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $1"; cat "$TMP/calls" 2>/dev/null; exit 1; }

mkdir -p "$TMP/repo/scripts" "$TMP/repo/logs" "$TMP/bin"
cp "$REPO/scripts/auto-update-agent.sh" "$TMP/repo/scripts/"

# Stub nix: records its arguments and the variables scheduled-check relies on.
# The propose step proposes $PROPOSES.
cat > "$TMP/nix" <<'EOF'
#!/usr/bin/env bash
echo "$* [$NIXOS_CONFIG_REPO $NIXOS_CONFIG_AGENT ${AWAKE:-}]" >> "$CALLS"
if [[ "$*" == *--propose-only ]]; then
  printf '%s' "${PROPOSES:-}" > "$NIXOS_CONFIG_REPO/logs/proposed-revision"
  exit "${PROPOSE_RC:-0}"
fi
exit "${ACTIVATE_RC:-0}"
EOF

# Stub power state, read from files so that the sleep stub can change it: each
# sleep applies $ON_SLEEP, e.g. "lid=No".
cat > "$TMP/bin/pmset" <<'EOF'
#!/usr/bin/env bash
echo "Now drawing from '$(cat "$STATE/power")'"
EOF
cat > "$TMP/bin/ioreg" <<'EOF'
#!/usr/bin/env bash
echo "  |   \"AppleClamshellState\" = $(cat "$STATE/lid")"
EOF
cat > "$TMP/bin/sleep" <<'EOF'
#!/usr/bin/env bash
echo "sleep" >> "$CALLS"
echo "${ON_SLEEP#*=}" > "$STATE/${ON_SLEEP%%=*}"
EOF
cat > "$TMP/bin/caffeinate" <<'EOF'
#!/usr/bin/env bash
[[ "$1" == -is ]] && shift && AWAKE=awake exec "$@"
EOF
chmod +x "$TMP/nix" "$TMP"/bin/*

run() { # <power source> <lid closed?> [env assignments]
  : > "$TMP/calls"
  echo "$1" > "$TMP/power"; echo "$2" > "$TMP/lid"; shift 2
  env NIX_BIN="$TMP/nix" CALLS="$TMP/calls" STATE="$TMP" PATH="$TMP/bin:$PATH" ON_SLEEP="lid=No" "$@" \
    /bin/bash "$TMP/repo/scripts/auto-update-agent.sh" > "$TMP/out"
}
calls() { cat "$TMP/calls"; }
vars="[$TMP/repo org.nixos.nixos-auto-update awake]"
propose="run $TMP/repo#scheduled-check -- --propose-only $vars"
activate="run $TMP/repo#scheduled-check -- --activate-only abc123 $vars"
both="$propose"$'\n'"$activate"

# --- a proposed revision is activated, and only that one -------------------
run "AC Power" No PROPOSES=abc123 || fail "healthy run failed"
[[ "$(calls)" == "$both" ]] || fail "wrong calls"

# --- nothing proposed: no activation, exit 0 -------------------------------
run "AC Power" No PROPOSES= || fail "no-op run failed"
[[ "$(calls)" == "$propose" ]] || fail "activated with nothing proposed"

# --- propose fails (2 = lock contention): keep its code, don't activate ----
run "AC Power" No PROPOSES=abc123 PROPOSE_RC=2; rc=$?
[[ $rc -eq 2 ]] || fail "expected the propose exit code 2, got $rc"
[[ "$(calls)" == "$propose" ]] || fail "activated after a failed propose"

# --- a failed activation is reflected in the exit code ---------------------
run "AC Power" No PROPOSES=abc123 ACTIVATE_RC=1; rc=$?
[[ $rc -eq 1 ]] || fail "expected the activate exit code 1, got $rc"

# --- power alone or an open lid alone is enough: no waiting ----------------
run "AC Power" Yes PROPOSES=abc123 || fail "run on power with the lid closed failed"
[[ "$(calls)" == "$both" ]] || fail "waited although on power"
run "Battery Power" No PROPOSES=abc123 || fail "run on battery with the lid open failed"
[[ "$(calls)" == "$both" ]] || fail "waited although the lid is open"

# --- lid closed on battery: nothing starts until that changes --------------
for change in "lid=No" "power=AC Power"; do
  run "Battery Power" Yes PROPOSES=abc123 ON_SLEEP="$change" || fail "waiting run failed ($change)"
  [[ "$(calls)" == "sleep"$'\n'"$both" ]] || fail "did not wait for $change"
  grep -q "waiting for power or an open lid" "$TMP/out" || fail "waiting is not logged"
done

# --- unreadable power state: run rather than wait forever ------------------
run "" "" PROPOSES=abc123 || fail "run with unknown power state failed"
[[ "$(calls)" == "$both" ]] || fail "waited on an unknown power state"

echo "PASS: test_auto_update_agent"
