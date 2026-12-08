#!/usr/bin/env bash
# Drives scripts/cask-upgrade.sh with a stub brew + osascript: one failing
# cask must not stop the others, skip-listed casks are never touched, and the
# job is silent unless something failed.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
STUB="$TMP/bin"; mkdir -p "$STUB"
fail() { echo "FAIL: $1"; exit 1; }

# Stub brew: `outdated` prints $OUTDATED (or fails when OUTDATED_FAIL=1);
# `upgrade --cask X` is recorded and fails for any cask named in $BAD_CASKS.
cat > "$STUB/brew" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == "outdated" ]]; then
  [[ "${OUTDATED_FAIL:-}" == 1 ]] && exit 1
  printf '%s' "${OUTDATED:-}"; exit 0
fi
if [[ "$1" == "upgrade" ]]; then
  echo "$3" >> "$CALLS"
  [[ " ${BAD_CASKS:-} " == *" $3 "* ]] && { echo "boom $3" >&2; exit 1; }
  exit 0
fi
exit 2
EOF
cat > "$STUB/osascript" <<'EOF'
#!/usr/bin/env bash
echo "$@" >> "$NOTIFY"
EOF
chmod +x "$STUB"/*

run() { # env assignments are passed by the caller
  : > "$TMP/calls"; : > "$TMP/notify"; rm -f "$TMP/log"
  env PATH="$STUB:$PATH" BREW="$STUB/brew" CALLS="$TMP/calls" NOTIFY="$TMP/notify" \
    CASK_UPGRADE_LOG="$TMP/log" "$@" bash "$REPO/scripts/cask-upgrade.sh"
}

# --- nothing outdated: silent, exit 0, no upgrades -----------------------
run OUTDATED="" || fail "no-op run failed"
[[ ! -s "$TMP/calls" ]] || fail "upgraded something with nothing outdated"
[[ ! -s "$TMP/notify" ]] || fail "notified on a no-op run"

# --- all succeed: every cask upgraded, still silent ----------------------
run OUTDATED=$'libreoffice\nzed\n' || fail "healthy run failed"
[[ "$(tr '\n' ' ' < "$TMP/calls")" == "libreoffice zed " ]] || fail "wrong upgrades: $(cat "$TMP/calls")"
[[ ! -s "$TMP/notify" ]] || fail "notified on a healthy run"
grep -q "upgraded libreoffice" "$TMP/log" || fail "success not logged"

# --- one failure doesn't stop the rest; notification names it ------------
run OUTDATED=$'a\nbad\nc\n' BAD_CASKS=bad && fail "failure not reflected in exit code"
[[ "$(tr '\n' ' ' < "$TMP/calls")" == "a bad c " ]] || fail "failure stopped later casks: $(cat "$TMP/calls")"
grep -q "bad" "$TMP/notify" || fail "failed cask not named in notification"
grep -q "a, \|c " "$TMP/notify" && fail "notification named casks that succeeded"

# --- skip list is honored -------------------------------------------------
run OUTDATED=$'docker-desktop\nlibreoffice\n' || fail "skip run failed"
[[ "$(tr '\n' ' ' < "$TMP/calls")" == "libreoffice " ]] || fail "skip-listed cask was upgraded: $(cat "$TMP/calls")"

# --- brew outdated itself failing notifies and fails ----------------------
run OUTDATED_FAIL=1 && fail "brew outdated failure was swallowed"
grep -q "outdated" "$TMP/notify" || fail "no notification when brew outdated failed"

echo "PASS: test_cask_upgrade"
