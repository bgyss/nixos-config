#!/bin/bash
# Entry point of the daily `nixos-auto-update` launchd agent (hosts/darwin/default.nix).
#
# Lives in the checkout, not the Nix store, so the agent's plist never changes.
# Activation unloads every agent whose plist changed, and this agent is the one
# running the activation: with a store path in the plist, a nixpkgs bump made the
# updater kill its own switch half-way through (2026-12-23).
#
# Env override (tests): NIX_BIN.
set -uo pipefail

# With the lid closed on battery, macOS wakes for a few seconds at a time, and a
# run started then took 3 to 11 hours (2026-12-20 to 22). Anything unexpected
# from these two commands means "don't wait", so updates can't silently stop.
lid_closed_on_battery() {
  pmset -g batt | grep -q "'Battery Power'" &&
    ioreg -r -k AppleClamshellState -d 1 | grep -q '"AppleClamshellState" = Yes'
}

# Run one scheduled-check step, keeping the Mac awake until it ends (-s: even with
# the lid closed, on power).
step() {
  if lid_closed_on_battery; then
    echo "$(date '+%F %T') lid closed on battery: waiting for power or an open lid"
    while lid_closed_on_battery; do sleep 60; done
  fi
  caffeinate -is "$nix" run "$repo#scheduled-check" -- "$@"
}

# A function, so bash has read the whole file before the run changes the checkout.
main() {
  /bin/wait4path /nix/store
  local nix="${NIX_BIN:-/nix/var/nix/profiles/default/bin/nix}" repo rev
  repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  export NIXOS_CONFIG_REPO="$repo" # locate_flake() uses this, not the network-dependent registry
  # Tells scheduled-check which agent it runs in, so it never activates a change to
  # that agent. XPC_SERVICE_NAME can't: macOS resets it to 0 in child processes.
  export NIXOS_CONFIG_AGENT=org.nixos.nixos-auto-update

  step --propose-only || return
  rev="$(cat "$repo/logs/proposed-revision" 2>/dev/null)"
  [[ -z "$rev" ]] && return 0 # nothing proposed; nothing to activate
  step --activate-only "$rev"
}
main; exit
