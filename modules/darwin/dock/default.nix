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
      homeDir = config.users.users.${config.system.primaryUser}.home;
      appEntries = filter (e: e.section == "apps") cfg.entries;
      appPaths = concatMapStringsSep " " (e: "'${removeSuffix "/" e.path}'") appEntries;
      # Some apps (Discord, Steam) install a thin launcher in /Applications that
      # runs the real app from a copy under ~/Library, which the Dock shows as a
      # second tile while running. Both pieces below match tiles to configured
      # entries by Dock label (the app name) and only ever follow copies under
      # ~/Library/, so any such app is handled without per-app config.
      #
      # Activation: map a tile running from ~/Library back to its configured
      # path so the no-op check below doesn't see it as drift.
      bundleMap = ''
        map=$(for p in ${appPaths}; do
          printf '%s\t%s\n' "$(/usr/bin/basename "$p" .app)" "$p"
        done)
      '';
      # User agent: repoint a pinned tile at the running ~/Library copy of the
      # same bundle ID (or back at the configured path if that copy is gone).
      # It runs every 30 s, so it reads each list once and starts no process per
      # app; doing both per app cost over an hour of CPU a day.
      #
      # Ghost tiles: after an activation replaces a launcher app, LaunchServices
      # can keep the dead launcher registered as "exited-with-subordinates"
      # because its idle Electron updater job (<bundle>.ShipIt) is still loaded
      # in launchd; the Dock then draws an extra running tile that quitting the
      # app doesn't clear. Remove such idle ShipIt jobs (the updater re-creates
      # them on demand). A job with a live pid (mid-update) is left alone.
      followScript = ''
        declare -A app=() copy=() # tile label -> configured path, bundle ID -> running copy
        for p in ${appPaths}; do
          name=''${p##*/}
          app[''${name%.app}]=$p
        done

        # `lsappinfo list`, not `info -app`: the latter finds nothing when a
        # stale registration of the launcher sits alongside the real copy.
        while IFS=$'\t' read -r kind key path; do
          if [ "$kind" = copy ]; then
            : "''${copy[$key]:=$path}"
          elif /bin/launchctl list | /usr/bin/awk -v j="$key" '$3 == j && $1 == "-" { f = 1 } END { exit !f }'; then
            /bin/launchctl remove "$key"
          fi
        done < <(/usr/bin/lsappinfo list | /usr/bin/awk -F'"' -v lib='${homeDir}/Library/' '
          /^ *[0-9]+\) / { id = ""; exited = 0 }
          /bundleID="/ { id = $2 }
          /bundle path="/ && id != "" && index($2, lib) == 1 { print "copy\t" id "\t" $2 }
          /exited-with-subordinates/ { exited = 1 }
          exited && /loadedJobs:/ && match($0, /"[^"]*\.ShipIt"/) { print "ghost\t" substr($0, RSTART + 1, RLENGTH - 2) }
        ')

        while IFS=$'\t' read -r label url _ _ id; do
          path=''${app[''${label:-?}]:-}
          [ -e "$path/Contents/Info.plist" ] || continue
          app[$label]= # only the first tile with this label, like retarget-tile.py
          cur=''${url#file://}
          cur=''${cur%/}
          cur=''${cur//%20/ }
          # dockutil adds tiles without a bundle ID; the Dock usually fills it in.
          [ -n "$id" ] || id=$(/usr/bin/defaults read "$path/Contents/Info" CFBundleIdentifier) || continue
          # Not running from ~/Library: always point back at the configured
          # launcher. The ~/Library copy still exists after the app quits, but
          # launching it directly (bypassing the launcher) silently does
          # nothing for Steam, so a tile left there is a dead button.
          target=''${copy[$id]:-$path}
          if [ "$cur" != "$target" ]; then
            ${pkgs.python3.interpreter} -I ${./retarget-tile.py} "$label" "$target" "$id"
          fi
        done < <(${dockutil} --list)
      '';
    in
    {
      launchd.user.agents.dock-follow-running = mkIf (appEntries != [ ]) {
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
        ${bundleMap}
        current=$(sudo -u ${config.system.primaryUser} ${dockutil} --list \
          | MAP="$map" /usr/bin/awk -F'\t' -v lib='${homeDir}/Library/' '
            BEGIN { n = split(ENVIRON["MAP"], L, "\n"); for (i = 1; i <= n; i++) { split(L[i], kv, "\t"); m[kv[1]] = kv[2] } }
            { p = $2; sub(/^file:\/\//, "", p); gsub(/%20/, " ", p); sub(/\/$/, "", p)
              if (index(p, lib) == 1 && ($1 in m)) p = m[$1]
              print p }')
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
