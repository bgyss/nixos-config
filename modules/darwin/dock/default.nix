{
  config,
  pkgs,
  lib,
  ...
}:

# Original source: https://gist.github.com/antifuchs/10138c4d838a63c0a05e725ccd7bccdd

with lib;
let
  cfg = config.local.dock;
  inherit (pkgs) stdenv;
  # Use Homebrew dockutil to avoid building Swift from source
  dockutil = "/opt/homebrew/bin/dockutil";
in
{
  options = {
    local.dock.enable = mkOption {
      description = "Enable dock";
      default = stdenv.isDarwin;
      example = false;
    };

    local.dock.entries = mkOption {
      description = "Entries on the Dock";
      type =
        with types;
        listOf (submodule {
          options = {
            path = lib.mkOption { type = str; };
            section = lib.mkOption {
              type = str;
              default = "apps";
            };
            options = lib.mkOption {
              type = str;
              default = "";
            };
            runningPathPattern = lib.mkOption {
              type = nullOr str;
              default = null;
              description = ''
                For apps whose /Applications bundle is only a launcher that
                starts the real app from a versioned copy elsewhere (Discord):
                an anchored ERE matching that real bundle's path. A running
                copy that doesn't match the pinned tile's path gets a second
                Dock tile, so a user agent repoints the tile at whichever
                matching copy is running, and back at `path` if the copy it
                points to is deleted. The activation reset also treats a tile
                matching this pattern as equal to `path`.
              '';
            };
            label = lib.mkOption {
              type = nullOr str;
              default = null;
              description = "Dock tile label; required with runningPathPattern.";
            };
          };
        });
      readOnly = true;
    };
  };

  config = mkIf cfg.enable (
    let
      normalize = path: if hasSuffix ".app" path then path + "/" else path;
      # Run each dockutil call directly under `sudo -u` (the activation
      # script already runs as root). Do NOT wrap these in `bash -c '...'`:
      # each `--add '<path>'` contains its own single quotes, which would
      # prematurely close the wrapper quote and mangle every entry.
      createEntries = concatMapStrings (
        entry:
        "sudo -u ${config.system.primaryUser} ${dockutil} --no-restart --add '${normalize entry.path}' --section ${entry.section} ${entry.options}\n"
      ) cfg.entries;
      # Desired Dock contents (normalized, in order) for the no-op check below.
      desiredList = concatMapStrings (entry: "${normalize entry.path}\n") cfg.entries;
      followEntries = filter (e: e.runningPathPattern != null) cfg.entries;
      stripSlash = p: removeSuffix "/" p;
      # Map a followed tile's current (versioned) path back to its configured
      # path, so the no-op check below doesn't see it as drift.
      followSed = concatMapStrings (
        e: " -e 's#^${e.runningPathPattern}$#${stripSlash e.path}#'"
      ) followEntries;
      followScript = concatMapStrings (e: ''
        cur=$(${dockutil} --list | /usr/bin/awk -F'\t' -v l='${e.label}' '$1==l {print $2; exit}' \
          | /usr/bin/sed -e 's|^file://||' -e 's|%20| |g' -e 's|/$||')
        if [ -n "$cur" ]; then
          running=$(/bin/ps -axo comm= | /usr/bin/grep -m1 -E '^${e.runningPathPattern}/Contents/MacOS/[^/]+$' || true)
          target=""
          if [ -n "$running" ]; then
            target="''${running%/Contents/MacOS/*}"
          elif [ ! -d "$cur" ]; then
            target='${stripSlash e.path}'
          fi
          if [ -n "$target" ] && [ "$cur" != "$target" ]; then
            ${dockutil} --add "$target" --replacing '${e.label}'
          fi
        fi
      '') followEntries;
    in
    {
      assertions = map (e: {
        assertion = e.label != null;
        message = "local.dock.entries: ${e.path} sets runningPathPattern but no label";
      }) followEntries;

      launchd.user.agents.dock-follow-running = mkIf (followEntries != [ ]) {
        script = ''
          set -u
          ${followScript}
        '';
        serviceConfig = {
          RunAtLoad = true;
          StartInterval = 30;
        };
      };

      system.activationScripts.postActivation.text = ''
        # Skip the destructive reset when the Dock already matches, so an
        # unchanged config doesn't wipe and restart the Dock on every rebuild.
        desired=$(cat <<'DOCK_EOF'
        ${desiredList}DOCK_EOF
        )
        current=$(sudo -u ${config.system.primaryUser} ${dockutil} --list \
          | cut -f2 | sed -e 's|^file://||' -e 's|%20| |g' \
          | sed -E -e 's|/$||'${followSed})
        if [ "$(printf '%s\n' "$desired" | sed -e 's/^ *//' -e 's|/$||')" = "$current" ]; then
          echo >&2 "Dock already matches configuration; leaving it untouched."
        else
        echo >&2 "Setting up the Dock (declarative reset)..."
        echo >&2 "Removing all existing Dock items."
        sudo -u ${config.system.primaryUser} ${dockutil} --no-restart --remove all || true
        echo >&2 "Adding configured Dock entries."
        ${createEntries}
        echo >&2 "Restarting Dock."
        sudo -u ${config.system.primaryUser} killall Dock || true
        # `killall Dock` returns before macOS finishes writing/reloading
        # com.apple.dock.plist, so a stale entry (e.g. a removed app,
        # showing as a "?" tile) can survive the reset. Re-run the same
        # remove+add pass once more after a short delay as a verification
        # pass, then do a final Dock restart.
        sleep 2
        sudo -u ${config.system.primaryUser} ${dockutil} --no-restart --remove all || true
        ${createEntries}
        sudo -u ${config.system.primaryUser} killall Dock || true
        fi
      '';
    }
  );
}
