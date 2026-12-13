{
  config,
  pkgs,
  lib,
  home-manager,
  user,
  ...
}:

let
  # Define the content of your file as a derivation
  myEmacsLauncher = pkgs.writeScript "emacs-launcher.command" ''
    #!/bin/sh
    emacsclient -c -n &
  '';
  sharedFiles = import ../shared/files.nix { inherit config pkgs; };
  additionalFiles = import ./files.nix { inherit user config pkgs; };
  android = import ./android.nix { inherit pkgs; };

  # AeroSpace workspaces beyond 1-9: letter-keyed, matching upstream's default-config
  # convention (A-Z). h/j/k/l are excluded (reserved for vim-style focus/move) and f is
  # excluded (bound to fullscreen), leaving 21 extra workspaces on top of 1-9 for 30 total.
  #
  # Bound under ctrl-alt (not plain alt): on the US keyboard layout, Option is the acute-
  # accent dead key, so a bare alt-<vowel> binding here swallows the keystroke globally
  # before macOS's text input layer can start dead-key composition, breaking á/é/í/ó/ú
  # everywhere (Ghostty/tmux, but really any app) system-wide.
  extraWorkspaceLetters = lib.stringToCharacters "abcdegimnopqrstuvwxyz";
  workspaceSwitchBindings = lib.listToAttrs (
    map (letter: {
      name = "ctrl-alt-${letter}";
      value = "workspace ${lib.toUpper letter}";
    }) extraWorkspaceLetters
  );
  workspaceMoveBindings = lib.listToAttrs (
    map (letter: {
      name = "ctrl-alt-shift-${letter}";
      value = "move-node-to-workspace ${lib.toUpper letter}";
    }) extraWorkspaceLetters
  );
  # Apps grouped onto shared workspaces (letters not used by the explicit rules in
  # on-window-detected below). Every installed GUI app should land somewhere
  # predictable; AeroSpace only runs these once per new window, so a manual
  # move-node-to-workspace sticks until the window is re-created.
  groupedWorkspaceApps = {
    Q = [
      "com.tinyspeck.slackmacgap"
      "net.whatsapp.WhatsApp"
      "ru.keepcoder.Telegram"
      "com.microsoft.teams2"
    ];
    R = [
      "md.obsidian"
      "notion.mail.id"
      "com.microsoft.Outlook"
    ];
    S = [
      "com.apple.Safari"
      "org.mozilla.firefox"
      "company.thebrowser.Browser"
      "company.thebrowser.dia"
      "com.kagi.kagimacOS"
    ];
    T = [
      "com.apple.dt.Xcode"
      "com.microsoft.VSCode"
      "dev.zed.Zed"
      "com.google.antigravity"
      "com.docker.docker"
      "com.insomnia.app"
      "com.tinyapp.TablePlus"
      "at.eggerapps.Postico"
    ];
    U = [
      "com.spotify.client"
      "com.sonos.macController2"
      "org.videolan.vlc"
      "com.colliderli.iina"
      "com.amazon.aiv.AIVApp"
    ];
    V = [
      "com.figma.Desktop"
      "org.blenderfoundation.blender"
      "org.freecad.FreeCAD"
      "com.canva.affinity"
      "app.rive.editor"
      "app.rive.ea-editor"
      "com.scenegroup.cavalry"
      "ca.derivative.TouchDesigner"
    ];
    W = [
      "com.microsoft.Excel"
      "com.microsoft.Powerpoint"
      "com.microsoft.onenote.mac"
      "org.libreoffice.script"
    ];
    X = [
      "com.valvesoftware.steam"
      "com.epicgames.EpicGamesLauncher"
      "com.gog.galaxy"
    ];
    Y = [
      "com.apple.iBooksX"
      "com.amazon.Lassen"
      "com.yacreader.YACReader"
      "com.ToWatchList.SimpleComic"
    ];
    Z = [
      "org.m0k.transmission"
      "ch.protonvpn.mac"
    ];
  };
  groupedWindowRules = lib.concatLists (
    lib.mapAttrsToList (
      ws: ids:
      map (id: {
        "if".app-id = id;
        run = "move-node-to-workspace ${ws}";
      }) ids
    ) groupedWorkspaceApps
  );
  explicitWindowRules = [
    {
      "if".app-id = "com.mitchellh.ghostty";
      run = "move-node-to-workspace 1";
    }
    {
      # Rex disables its AX titlebar buttons, which trips AeroSpace's
      # dialog heuristic and floats new windows; force tiling until
      # upstream special-cases it (nikitabobko/AeroSpace#2427).
      "if".app-id = "com.superlogical.rex";
      run = [
        "layout tiling"
        "move-node-to-workspace 1"
      ];
    }
    {
      "if".app-id = "com.hey.app.desktop";
      run = "move-node-to-workspace 2";
    }
    {
      "if".app-id = "com.google.Chrome";
      run = "move-node-to-workspace 3";
    }
    {
      "if".app-id = "com.openai.codex";
      run = "move-node-to-workspace 4";
    }
    {
      "if".app-id = "com.anthropic.claudefordesktop";
      run = "move-node-to-workspace 5";
    }
    {
      "if".app-id = "com.hnc.Discord";
      run = "move-node-to-workspace 6";
    }
    {
      "if".app-id = "com.apple.MobileSMS";
      run = "move-node-to-workspace 7";
    }
    {
      "if".app-id = "com.valvesoftware.steam.helper";
      run = "move-node-to-workspace D";
    }
    {
      "if".app-id = "com.apple.Preview";
      run = "move-node-to-workspace 9";
    }
    {
      "if".app-id = "com.parallels.desktop.console";
      run = "move-node-to-workspace A";
    }
    {
      "if".app-id = "com.microsoft.Word";
      run = "move-node-to-workspace B";
    }
    {
      "if".app-id = "com.exafunction.windsurf";
      run = "move-node-to-workspace C";
    }
    {
      "if".app-id = "notion.id";
      run = "move-node-to-workspace 8";
    }
    {
      "if".app-id = "com.apple.news";
      run = "move-node-to-workspace E";
    }
    {
      "if".app-id = "com.1password.1password";
      run = "move-node-to-workspace G";
    }
    {
      "if".app-id = "io.tailscale.ipn.macos";
      run = "move-node-to-workspace N";
    }
    {
      "if".app-id = "com.apple.finder";
      run = "move-node-to-workspace O";
    }
    {
      "if".app-id = "com.adobe.acc.AdobeCreativeCloud";
      run = "move-node-to-workspace P";
    }
    {
      # Zoom spawns several separate windows per meeting (main,
      # meeting, floating toolbar, chat, participants) that tile
      # badly; float them instead of tiling, on their own workspace.
      "if".app-id = "us.zoom.xos";
      run = [
        "layout floating"
        "move-node-to-workspace I"
      ];
    }
  ];
  windowRules = explicitWindowRules ++ groupedWindowRules;

  # `app-id|workspace` for every rule that moves a window, in rule order (the
  # restore script keeps the first match, like on-window-detected does).
  workspaceRulesFile = pkgs.writeText "aerospace-workspace-rules.txt" (
    lib.concatMapStrings (
      rule:
      let
        moves = lib.filter (lib.hasPrefix "move-node-to-workspace ") (lib.toList rule.run);
      in
      lib.optionalString (
        moves != [ ]
      ) "${rule."if".app-id}|${lib.removePrefix "move-node-to-workspace " (lib.head moves)}\n"
    ) windowRules
  );

  # Snapshots window→workspace placement and restores it when AeroSpace
  # restarts (e.g. activation reloading its launchd agent), since AeroSpace
  # itself keeps placement only in memory.
  aerospaceWorkspaces = pkgs.writeShellApplication {
    name = "aerospace-workspaces";
    runtimeInputs = [
      pkgs.aerospace
      pkgs.coreutils
      pkgs.findutils
    ];
    runtimeEnv.WORKSPACE_RULES = workspaceRulesFile;
    text = builtins.readFile ./aerospace-workspaces.sh;
  };
in
{
  imports = [
    ./dock
  ];

  # It me
  users.users.${user} = {
    name = "${user}";
    home = "/Users/${user}";
    isHidden = false;
    shell = pkgs.zsh;
  };

  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = true;
      # Disabled (2026-07-14, second time): any cask upgrade failure aborts
      # the whole darwin-rebuild activation (set -e) before it reaches
      # home-manager/AeroSpace/Dock linking, since the homebrew step runs
      # before those in the generated activate script. First hit this via
      # blender's Cloudflare-blocked download; re-enabling then broke again
      # on zed (quarantine xattr permission error) and docker-desktop
      # (removing privileged helper tools needs an interactive sudo prompt,
      # which never works from an unattended build-switch). Run `brew
      # upgrade` manually/interactively when you want cask updates instead.
      upgrade = false;
      cleanup = "uninstall";
      extraFlags = [
        "--force"
        "--quiet"
      ];
    };

    global = {
      brewfile = true;
    };

    casks = pkgs.callPackage ./casks.nix { };
    brews = pkgs.callPackage ./brews.nix { };

    # To declare explicit taps or Mac App Store apps (masApps), see the recipes
    # in docs/recipes.md.
  };

  # Enable home-manager
  home-manager = {
    useGlobalPkgs = true;
    backupFileExtension = "hm-bak";
    sharedModules = [
      ./hm-nix-darwin-fix.nix
      ../shared/no-mise-direnv.nix
    ];
    users.${user} =
      {
        pkgs,
        config,
        lib,
        ...
      }:
      {
        home = {
          enableNixpkgsReleaseCheck = false;
          packages = pkgs.callPackage ./packages.nix { };
          file = lib.mkMerge [
            sharedFiles
            additionalFiles
            { "emacs-launcher.command".source = myEmacsLauncher; }
          ];
          sessionVariables = android.sessionVariables // {
            JAVA_HOME = "${pkgs.jdk17}";
          };
          inherit (android) sessionPath;
          stateVersion = "24.11";
          # Spotlight/Launchpad skip symlinks into /nix/store (what linkApps makes), so give
          # RetroArch a real copy in ~/Applications. Re-copied only when the store path changes.
          activation.copyRetroArch = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            src="${pkgs.retroarch}/Applications/RetroArch.app"
            dest="$HOME/Applications/RetroArch.app"
            stamp="$HOME/Applications/.RetroArch.store-path"
            if [[ ! -d "$dest" || "$(cat "$stamp" 2>/dev/null)" != "$src" ]]; then
              run rm -rf "$dest"
              run /usr/bin/ditto "$src" "$dest"
              run chmod -R u+w "$dest"
              run bash -c 'printf %s "$1" > "$2"' _ "$src" "$stamp"
            fi
          '';
          # Snapshot AeroSpace window placement right before launch agents are
          # reloaded, which restarts AeroSpace when its store path/plist changed.
          activation.snapshotAerospaceWorkspaces = lib.hm.dag.entryBefore [ "setupLaunchAgents" ] ''
            run ${lib.getExe aerospaceWorkspaces} save || true
          '';
          activation.copyRPCS3 = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            src="${pkgs.rpcs3}/Applications/RPCS3.app"
            dest="$HOME/Applications/RPCS3.app"
            stamp="$HOME/Applications/.RPCS3.store-path"
            if [[ ! -d "$dest" || "$(cat "$stamp" 2>/dev/null)" != "$src" ]]; then
              run rm -rf "$dest"
              run /usr/bin/ditto "$src" "$dest"
              run chmod -R u+w "$dest"
              run bash -c 'printf %s "$1" > "$2"' _ "$src" "$stamp"
            fi
          '';
        };
        # Use Determinate Nix; avoid Home Manager's nix module to prevent nix.package access when nix.enable is false.
        nix.enable = false;
        # Keep a fresh window→workspace snapshot for aerospace-workspaces restore
        # (covers crashes/KeepAlive restarts, not just activation).
        launchd.agents.aerospace-workspaces-snapshot = {
          enable = true;
          config = {
            ProgramArguments = [
              (lib.getExe aerospaceWorkspaces)
              "save"
            ];
            StartInterval = 60;
            RunAtLoad = true;
            ProcessType = "Background";
          };
        };
        programs = {
          home-manager.enable = true;

          aerospace = {
            enable = true;
            launchd.enable = true;
            settings = {
              # v2: persistent-workspaces is explicit instead of inferred from bindings.
              config-version = 2;
              persistent-workspaces = map toString (lib.range 1 9) ++ map lib.toUpper extraWorkspaceLetters;

              gaps = {
                inner.horizontal = 8;
                inner.vertical = 8;
                outer.left = 8;
                outer.bottom = 8;
                outer.top = 8;
                outer.right = 8;
              };

              default-root-container-layout = "tiles";
              default-root-container-orientation = "auto";
              accordion-padding = 30;

              # macOS 26 Tahoe's Accessibility API changes interact badly with
              # AeroSpace's auto-unhide logic: windows from other workspaces
              # bleed into the current one after switching, and Cmd+H-hidden
              # windows reappear almost immediately. Disabling this avoids that
              # class of bug (https://github.com/nikitabobko/AeroSpace/discussions/1969).
              automatically-unhide-macos-hidden-apps = false;

              on-focused-monitor-changed = [ "move-mouse monitor-lazy-center" ];

              # Windows are re-homed per these rules on AeroSpace restart too (see
              # aerospaceWorkspaces below), so a rebuild doesn't scramble them.
              after-startup-command = [ "exec-and-forget ${lib.getExe aerospaceWorkspaces} restore" ];

              on-window-detected = windowRules;

              mode.main.binding = {
                # Focus
                alt-h = "focus left";
                alt-j = "focus down";
                alt-k = "focus up";
                alt-l = "focus right";

                # Move windows
                alt-shift-h = "move left";
                alt-shift-j = "move down";
                alt-shift-k = "move up";
                alt-shift-l = "move right";

                # Resize
                alt-minus = "resize smart -50";
                alt-equal = "resize smart +50";

                # Layout
                alt-slash = "layout tiles horizontal vertical";
                alt-comma = "layout accordion horizontal vertical";
                alt-f = "fullscreen";
                alt-shift-space = "layout floating tiling";

                # Workspaces
                alt-1 = "workspace 1";
                alt-2 = "workspace 2";
                alt-3 = "workspace 3";
                alt-4 = "workspace 4";
                alt-5 = "workspace 5";
                alt-6 = "workspace 6";
                alt-7 = "workspace 7";
                alt-8 = "workspace 8";
                alt-9 = "workspace 9";

                # Move window to workspace
                alt-shift-1 = "move-node-to-workspace 1";
                alt-shift-2 = "move-node-to-workspace 2";
                alt-shift-3 = "move-node-to-workspace 3";
                alt-shift-4 = "move-node-to-workspace 4";
                alt-shift-5 = "move-node-to-workspace 5";
                alt-shift-6 = "move-node-to-workspace 6";
                alt-shift-7 = "move-node-to-workspace 7";
                alt-shift-8 = "move-node-to-workspace 8";
                alt-shift-9 = "move-node-to-workspace 9";

                # Cycle workspaces
                alt-left = "workspace prev";
                alt-right = "workspace next";
                alt-shift-left = "move-node-to-workspace prev";
                alt-shift-right = "move-node-to-workspace next";

                # Monitors
                alt-tab = "workspace-back-and-forth";
                alt-shift-tab = "move-workspace-to-monitor --wrap-around next";

                # Service mode
                alt-shift-semicolon = "mode service";
              }
              // workspaceSwitchBindings
              // workspaceMoveBindings;

              mode.service.binding = {
                esc = [
                  "reload-config"
                  "mode main"
                ];
                r = [
                  "flatten-workspace-tree"
                  "mode main"
                ];
                f = [
                  "layout floating tiling"
                  "mode main"
                ];
                backspace = [
                  "close-all-windows-but-current"
                  "mode main"
                ];
                enter = "mode main";
              };
            };
          };
        }
        // import ../shared/home-manager.nix { inherit config pkgs lib; };

        # Marked broken Oct 20, 2022 check later to remove this
        # https://github.com/nix-community/home-manager/issues/3344
        manual.manpages.enable = false;
      };
  };

  # Fully declarative dock using the latest from Nix Store
  local.dock.enable = true;
  local.dock.entries = [
    { path = "/System/Applications/Messages.app/"; }
    { path = "/Applications/Rex.app/"; }
    { path = "/Applications/Slack.app/"; }
    # Discord and Steam are launchers that run the real app from ~/Library;
    # the dock module keeps their tiles pointed at the running copy.
    { path = "/Applications/Discord.app/"; }
    { path = "/Applications/HEY.app/"; }
    { path = "/Applications/Notion.app/"; }
    { path = "/Applications/Devin.app/"; }
    { path = "/Applications/Google Chrome.app/"; }
    { path = "/Applications/ChatGPT.app/"; }
    { path = "/Applications/Claude.app/"; }
    { path = "/Applications/Docker.app/"; }
    { path = "/Applications/Microsoft Excel.app/"; }
    { path = "/System/Applications/FaceTime.app/"; }
    { path = "/Applications/Spotify.app/"; }
    { path = "/System/Applications/News.app/"; }
    { path = "/System/Applications/Photos.app/"; }
    { path = "/Applications/Steam.app/"; }
    # Pin the cask copy (what actually runs); a nix-store path here made the Dock
    # show a second tile for the running /Applications/IINA.app.
    { path = "/Applications/IINA.app/"; }
    { path = "/Applications/1Password.app/"; }
    { path = "/Applications/Tailscale.app/"; }
    { path = "/Applications/Utilities/Adobe Creative Cloud/ACC/Creative Cloud.app"; }
    {
      path = "${config.users.users.${user}.home}/Downloads";
      section = "others";
      options = "--sort name --view fan --display stack --sort datemodified";
    }
  ];
}
