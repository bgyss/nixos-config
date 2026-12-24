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

# A function, so bash has read the whole file before the run changes the checkout.
main() {
  /bin/wait4path /nix/store
  local nix="${NIX_BIN:-/nix/var/nix/profiles/default/bin/nix}" repo rev
  repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
  export NIXOS_CONFIG_REPO="$repo" # locate_flake() uses this, not the network-dependent registry
  # Tells scheduled-check which agent it runs in, so it never activates a change to
  # that agent. XPC_SERVICE_NAME can't: macOS resets it to 0 in child processes.
  export NIXOS_CONFIG_AGENT=org.nixos.nixos-auto-update

  "$nix" run "$repo#scheduled-check" -- --propose-only || return
  rev="$(cat "$repo/logs/proposed-revision" 2>/dev/null)"
  [[ -z "$rev" ]] && return 0 # nothing proposed; nothing to activate
  "$nix" run "$repo#scheduled-check" -- --activate-only "$rev"
}
main; exit
