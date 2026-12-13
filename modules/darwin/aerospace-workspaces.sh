# aerospace-workspaces — keep windows on their AeroSpace workspaces across
# AeroSpace restarts.
#
# AeroSpace holds window→workspace placement only in memory. When the launchd
# agent restarts (a darwin-rebuild that changes its store path or plist, a
# crash + KeepAlive), every window comes back on whatever workspace is
# visible. This script:
#
#   save [--force]  snapshot `window-id|app-id|workspace` (+ focused workspace)
#                   to $XDG_STATE_HOME/aerospace/windows.txt. Called every
#                   minute by a launchd agent and right before home-manager
#                   reloads launch agents. Refuses (unless --force) while a
#                   restore is in progress, so the pile-up right after a
#                   restart never overwrites the snapshot.
#   restore         run from AeroSpace's after-startup-command: move every
#                   window back to its snapshotted workspace; windows the
#                   snapshot doesn't know (e.g. after a reboot, when window ids
#                   change) fall back to the on-window-detected app rules.
#
# Expects WORKSPACE_RULES (a file of `app-id|workspace` lines, first match
# wins) in the environment; the nix wrapper sets it.

set -euo pipefail

state="${XDG_STATE_HOME:-$HOME/.local/state}/aerospace"
snapshot="$state/windows.txt"
restoring="$state/restoring"
format='%{window-id}|%{app-bundle-id}|%{workspace}'

alive() { aerospace list-workspaces --focused >/dev/null 2>&1; }
# Only user workspaces (1-9, A-Z) are valid targets; skip anything else
# (empty, macOS-native fullscreen/minimized pseudo-workspaces).
valid_ws() { [[ "$1" =~ ^[0-9A-Z]$ ]]; }
log() { echo "aerospace-workspaces: $*" >&2; }

save() {
  alive || exit 0
  # A restore is placing windows (the marker is ignored once it's over 2
  # minutes old, in case a restore died): keep the old snapshot.
  if [[ "${1:-}" != --force && -n "$(find "$restoring" -mmin -2 2>/dev/null)" ]]; then
    exit 0
  fi
  local windows focused tmp
  windows="$(aerospace list-windows --all --format "$format")" || exit 0
  focused="$(aerospace list-workspaces --focused)" || exit 0
  [[ -n "$windows" ]] || exit 0
  mkdir -p "$state"
  tmp="$(mktemp "$state/.windows.XXXXXX")"
  {
    printf '#focused|%s\n' "$focused"
    printf '%s\n' "$windows"
  } >"$tmp"
  mv -f "$tmp" "$snapshot"
}

restore() {
  mkdir -p "$state"
  touch "$restoring"
  trap 'rm -f "$restoring"' EXIT
  # Wait for the server to answer, then give it a moment to finish
  # discovering existing windows.
  local i
  for ((i = 0; i < 60; i++)); do
    alive && break
    sleep 1
  done
  alive || {
    log "server not responding; nothing restored"
    exit 1
  }
  sleep 2

  declare -A saved=() rules=()
  local focused="" id app ws
  if [[ -f "$snapshot" ]]; then
    while IFS='|' read -r id app ws; do
      if [[ "$id" == '#focused' ]]; then
        focused="$app"
      elif [[ -n "$id" ]]; then
        saved[$id]="$ws"
      fi
    done <"$snapshot"
  fi
  if [[ -n "${WORKSPACE_RULES:-}" && -f "$WORKSPACE_RULES" ]]; then
    while IFS='|' read -r app ws; do
      [[ -n "$app" && -z "${rules[$app]:-}" ]] && rules[$app]="$ws"
    done <"$WORKSPACE_RULES"
  fi

  # AeroSpace keeps discovering already-open windows for a few seconds after
  # startup (and does not run on-window-detected for them), so sweep several
  # times. Each window is placed once; later sweeps only pick up windows that
  # weren't listed yet, so a move you make meanwhile isn't undone.
  declare -A handled=()
  local target matched=0 moved=0 pass
  for pass in 0 3 6 10; do
    sleep "$pass"
    while IFS='|' read -r id app ws; do
      [[ -n "$id" && -z "${handled[$id]:-}" ]] || continue
      handled[$id]=1
      if [[ -n "${saved[$id]:-}" ]]; then
        target="${saved[$id]}"
        matched=$((matched + 1))
      else
        target="${rules[$app]:-}"
      fi
      valid_ws "$target" || continue
      [[ "$target" == "$ws" ]] && continue
      if aerospace move-node-to-workspace --window-id "$id" "$target" 2>/dev/null; then
        moved=$((moved + 1))
      fi
    done < <(aerospace list-windows --all --format "$format")

    # Only bring back the previously focused workspace on a genuine restart
    # (snapshot ids still live), not after a reboot.
    if [[ "$pass" == 0 ]] && ((matched > 0)) && valid_ws "$focused"; then
      aerospace workspace "$focused" 2>/dev/null || true
    fi
  done

  log "moved $moved window(s) ($matched matched from snapshot)"
  # Re-snapshot the restored layout right away.
  save --force
}

case "${1:-}" in
save)
  shift
  save "$@"
  ;;
restore) restore ;;
*)
  echo "usage: aerospace-workspaces {save [--force]|restore}" >&2
  exit 2
  ;;
esac
