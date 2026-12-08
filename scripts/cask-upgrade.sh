#!/usr/bin/env bash
# Weekly Homebrew cask upgrade, run by the `cask-upgrade` user launchd agent.
#
# Why this is a separate job and not `homebrew.onActivation.upgrade = true`:
# activation runs `brew bundle` under `set -e` *before* home-manager/AeroSpace/
# Dock linking, so a single failing cask upgrade aborts the whole rebuild (it
# did, repeatedly: blender's Cloudflare-blocked download, zed's quarantine
# xattr, docker-desktop's interactive sudo). Here every cask is upgraded on its
# own, so one failure never blocks the others or a rebuild.
#
# Only casks Homebrew reports as outdated WITHOUT --greedy are touched: casks
# that self-update (chatgpt, claude, ...) are left to their own updaters.
# Versions come from the cask taps pinned in flake.lock, which the daily
# update pipeline keeps current, so this never sees a version newer than that.
#
# Silent when everything succeeds; a notification names any cask that failed.
# Env overrides (tests): BREW, CASK_UPGRADE_SKIP, CASK_UPGRADE_LOG,
# CASK_UPGRADE_TIMEOUT.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=update-notify.sh
source "$SCRIPT_DIR/update-notify.sh"

BREW="${BREW:-/opt/homebrew/bin/brew}"
LOG="${CASK_UPGRADE_LOG:-$SCRIPT_DIR/../logs/cask-upgrade.log}"
# Casks that need an interactive sudo prompt (privileged helper tools / launchd
# services), which an unattended job can never answer: the upgrade just hangs
# until the timeout. spotify and visual-studio-code also update themselves and
# were already newer than Homebrew's record when this list was written. To
# upgrade one by hand: `brew upgrade --cask <name>` in a terminal.
SKIP="${CASK_UPGRADE_SKIP:-docker-desktop spotify visual-studio-code}"
TMO="${CASK_UPGRADE_TIMEOUT:-300}"

mkdir -p "$(dirname "$LOG")"
log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >>"$LOG"; }

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ENV_HINTS=1

if ! outdated="$("$BREW" outdated --cask --quiet 2>>"$LOG")"; then
  log "brew outdated --cask failed"
  notify "Cask upgrade failed" "brew outdated --cask failed — see logs/cask-upgrade.log"
  exit 1
fi

if [[ -z "$outdated" ]]; then
  log "all casks up to date"
  exit 0
fi

failed=() upgraded=()
while IFS= read -r cask; do
  [[ -z "$cask" ]] && continue
  if [[ " $SKIP " == *" $cask "* ]]; then
    log "skip $cask (in skip list)"
    continue
  fi
  run=("$BREW" upgrade --cask "$cask")
  command -v timeout >/dev/null 2>&1 && run=(timeout "$TMO" "${run[@]}")
  if out="$("${run[@]}" 2>&1 </dev/null)"; then
    log "upgraded $cask"
    upgraded+=("$cask")
  else
    log "FAILED $cask: $(printf '%s' "$out" | tail -3 | tr '\n' ' ')"
    failed+=("$cask")
  fi
done <<<"$outdated"

log "done: ${#upgraded[@]} upgraded, ${#failed[@]} failed"
if [[ ${#failed[@]} -gt 0 ]]; then
  notify "Cask upgrade failed" "${failed[*]} — see logs/cask-upgrade.log"
  exit 1
fi
exit 0
