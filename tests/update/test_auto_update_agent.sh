#!/usr/bin/env bash
# Drives scripts/auto-update-agent.sh (the launchd agent's entry point) with a
# stub nix: propose first, then activate exactly the revision that was proposed.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
fail() { echo "FAIL: $1"; cat "$TMP/calls" 2>/dev/null; exit 1; }

mkdir -p "$TMP/repo/scripts" "$TMP/repo/logs"
cp "$REPO/scripts/auto-update-agent.sh" "$TMP/repo/scripts/"

# Stub nix: records its arguments and the variables scheduled-check relies on.
# The propose step proposes $PROPOSES.
cat > "$TMP/nix" <<'EOF'
#!/usr/bin/env bash
echo "$* [$NIXOS_CONFIG_REPO $NIXOS_CONFIG_AGENT]" >> "$CALLS"
if [[ "$*" == *--propose-only ]]; then
  printf '%s' "${PROPOSES:-}" > "$NIXOS_CONFIG_REPO/logs/proposed-revision"
  exit "${PROPOSE_RC:-0}"
fi
exit "${ACTIVATE_RC:-0}"
EOF
chmod +x "$TMP/nix"

run() { # env assignments are passed by the caller
  : > "$TMP/calls"
  env NIX_BIN="$TMP/nix" CALLS="$TMP/calls" "$@" /bin/bash "$TMP/repo/scripts/auto-update-agent.sh"
}
vars="[$TMP/repo org.nixos.nixos-auto-update]"
propose="run $TMP/repo#scheduled-check -- --propose-only $vars"
activate="run $TMP/repo#scheduled-check -- --activate-only abc123 $vars"

# --- a proposed revision is activated, and only that one -------------------
run PROPOSES=abc123 || fail "healthy run failed"
[[ "$(cat "$TMP/calls")" == "$propose"$'\n'"$activate" ]] || fail "wrong calls"

# --- nothing proposed: no activation, exit 0 -------------------------------
run PROPOSES= || fail "no-op run failed"
[[ "$(cat "$TMP/calls")" == "$propose" ]] || fail "activated with nothing proposed"

# --- propose fails (2 = lock contention): keep its code, don't activate ----
run PROPOSES=abc123 PROPOSE_RC=2; rc=$?
[[ $rc -eq 2 ]] || fail "expected the propose exit code 2, got $rc"
[[ "$(cat "$TMP/calls")" == "$propose" ]] || fail "activated after a failed propose"

# --- a failed activation is reflected in the exit code ---------------------
run PROPOSES=abc123 ACTIVATE_RC=1; rc=$?
[[ $rc -eq 1 ]] || fail "expected the activate exit code 1, got $rc"

echo "PASS: test_auto_update_agent"
