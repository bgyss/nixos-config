{
  config,
  pkgs,
  lib,
  ...
}:

let
  name = "Brian Gyss";
  user = "briangyss";
  email = "bgyss@hey.com";
in
{
  autojump = {
    enable = true;
    enableZshIntegration = true;
  };

  direnv = {
    enable = true;
    enableZshIntegration = true;
    config = {
      global = {
        hide_env_diff = true;
      };
    };
    nix-direnv.enable = true;
    # Must stay false: mise's direnv integration is deprecated (removed in mise
    # 2027.10.4) and warns in every direnv directory. Enforced by an assertion in
    # ./no-mise-direnv.nix; mise is activated in zsh instead.
    mise.enable = false;
  };

  # Shared shell configuration
  zsh = {
    enable = true;
    autocd = false;
    plugins = [
      {
        name = "powerlevel10k";
        src = pkgs.zsh-powerlevel10k;
        file = "share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
      }
      {
        name = "powerlevel10k-config";
        src = lib.cleanSource ./config;
        file = "p10k.zsh";
      }
    ];

    # Static env vars and aliases live in structured options; the imperative
    # shell logic (PATH, functions, brew/mise/tmux/agenix wiring) lives in a
    # standalone, testable script file sourced early (F7).
    sessionVariables = {
      # Remove history data we don't want to see
      HISTIGNORE = "pwd:ls:cd";
      # Emacs is my editor
      ALTERNATE_EDITOR = "";
      EDITOR = "emacsclient -t";
      VISUAL = "emacsclient -c -a emacs";
    };

    shellAliases = {
      # Use difftastic, syntax-aware diffing
      diff = "difft";
      # Always color ls and group directories
      ls = "ls --color=auto";
      ll = "eza -la --sort=newest -I '.DS_Store'";
    };

    initContent = lib.mkBefore (builtins.readFile ./config/zsh/init.zsh);

    # A full compinit (security check, scan for new completions) slows every
    # shell. Run it once a day and after a rebuild, which touches both profile
    # directories; otherwise -C just loads the dump.
    completionInit = ''
      autoload -U compinit
      () {
        local -a zdump=(''${ZDOTDIR:-$HOME}/.zcompdump(N.mh-24))
        if [[ $zdump -nt /nix/var/nix/profiles && $zdump -nt ~/.local/state/nix/profiles ]]; then
          compinit -C
        else
          compinit && touch ''${ZDOTDIR:-$HOME}/.zcompdump
        fi
      }
    '';
  };

  git = {
    enable = true;
    ignores = [ "*.swp" ];
    signing.format = "openpgp";
    lfs = {
      enable = true;
    };
    settings = {
      user = {
        inherit name;
        inherit email;
      };
      init.defaultBranch = "main";
      core = {
        editor = "vim";
        autocrlf = "input";
      };
      pull.rebase = true;
      rebase.autoStash = true;
    };
  };

  jujutsu = {
    enable = true;
    settings = {
      user = {
        name = "Brian Gyss";
        email = "bgyss@hey.com";
      };

      git = {
        colocate = true;
      };
    };
  };

  vim = {
    enable = true;
    plugins = with pkgs.vimPlugins; [
      vim-airline
      vim-airline-themes
      vim-startify
      vim-tmux-navigator
    ];
    settings = {
      ignorecase = true;
    };
    extraConfig = ''
      "" General
      set number
      set history=1000
      set nocompatible
      set modelines=0
      set encoding=utf-8
      set scrolloff=3
      set showmode
      set showcmd
      set hidden
      set wildmenu
      set wildmode=list:longest
      set cursorline
      set ttyfast
      set nowrap
      set ruler
      set backspace=indent,eol,start
      set laststatus=2
      set clipboard=autoselect

      " Dir stuff
      set nobackup
      set nowritebackup
      set noswapfile
      set backupdir=~/.config/vim/backups
      set directory=~/.config/vim/swap

      " Relative line numbers for easy movement
      set relativenumber
      set rnu

      "" Whitespace rules
      set tabstop=8
      set shiftwidth=2
      set softtabstop=2
      set expandtab

      "" Searching
      set incsearch
      set gdefault

      "" Statusbar
      set nocompatible " Disable vi-compatibility
      set laststatus=2 " Always show the statusline
      let g:airline_theme='bubblegum'
      let g:airline_powerline_fonts = 1

      "" Local keys and such
      let mapleader=","
      let maplocalleader=" "

      "" Change cursor on mode
      :autocmd InsertEnter * set cul
      :autocmd InsertLeave * set nocul

      "" File-type highlighting and configuration
      syntax on
      filetype on
      filetype plugin on
      filetype indent on

      "" Paste from clipboard
      nnoremap <Leader>, "+gP

      "" Copy from clipboard
      xnoremap <Leader>. "+y

      "" Move cursor by display lines when wrapping
      nnoremap j gj
      nnoremap k gk

      "" Map leader-q to quit out of window
      nnoremap <leader>q :q<cr>

      "" Move around split
      nnoremap <C-h> <C-w>h
      nnoremap <C-j> <C-w>j
      nnoremap <C-k> <C-w>k
      nnoremap <C-l> <C-w>l

      "" Easier to yank entire line
      nnoremap Y y$

      "" Move buffers
      nnoremap <tab> :bnext<cr>
      nnoremap <S-tab> :bprev<cr>

      "" Like a boss, sudo AFTER opening the file to write
      cmap w!! w !sudo tee % >/dev/null

      let g:startify_lists = [
        \ { 'type': 'dir',       'header': ['   Current Directory '. getcwd()] },
        \ { 'type': 'sessions',  'header': ['   Sessions']       },
        \ { 'type': 'bookmarks', 'header': ['   Bookmarks']      }
        \ ]

      let g:startify_bookmarks = [
        \ '~/.local/share/src',
        \ ]

      let g:airline_theme='bubblegum'
      let g:airline_powerline_fonts = 1
    '';
  };

  alacritty = {
    enable = true;
    settings = {
      cursor = {
        style = "Block";
      };

      window = {
        opacity = 1.0;
        padding = {
          x = 24;
          y = 24;
        };
      };

      font = {
        normal = {
          family = "MesloLGS NF";
          style = "Regular";
        };
        size = lib.mkMerge [
          (lib.mkIf pkgs.stdenv.hostPlatform.isLinux 10)
          (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin 14)
        ];
      };

      dynamic_padding = true;
      decorations = "full";
      title = "Terminal";
      class = {
        instance = "Alacritty";
        general = "Alacritty";
      };

      colors = {
        primary = {
          background = "0x1f2528";
          foreground = "0xc0c5ce";
        };

        normal = {
          black = "0x1f2528";
          red = "0xec5f67";
          green = "0x99c794";
          yellow = "0xfac863";
          blue = "0x6699cc";
          magenta = "0xc594c5";
          cyan = "0x5fb3b3";
          white = "0xc0c5ce";
        };

        bright = {
          black = "0x65737e";
          red = "0xec5f67";
          green = "0x99c794";
          yellow = "0xfac863";
          blue = "0x6699cc";
          magenta = "0xc594c5";
          cyan = "0x5fb3b3";
          white = "0xd8dee9";
        };
      };
    };
  };

  btop = {
    enable = true;
    settings = {
      # btop 1.4.6 on macOS intermittently freezes: the "Stall in Runner thread"
      # watchdog calls pthread_cancel, which can't interrupt a semaphore wait, so
      # the main thread hangs in pthread_join (aristocratos/btop#1349; fixed on
      # main by #1662, unreleased as of 1.4.7). Sensor collection is the stalling
      # path, so skip it. Drop these once a release ships the fix.
      check_temp = false;
      show_cpu_watts = false;
      # Sensors alone weren't enough: the disk collector also statvfs()es every
      # mount, and btop's default use_fstab=true disables only_physical, so the
      # SMB shares (/Volumes/media etc.) get polled. A slow/asleep SMB server
      # blocks that call past the stall watchdog and triggers the same hang.
      use_fstab = false;
      only_physical = true;
      # The config is a read-only store symlink; btop would otherwise try to
      # rewrite it on exit.
      save_config_on_exit = false;
    };
  };

  ghostty = {
    enable = true;
    # nixpkgs' ghostty package is Linux-only; on Darwin the app comes from the
    # Homebrew cask (see modules/darwin/casks.nix) and this module just manages
    # its config file at $XDG_CONFIG_HOME/ghostty/config (or ~/.aerospace-style
    # fallback path if xdg is disabled).
    package = if pkgs.stdenv.hostPlatform.isDarwin then null else pkgs.ghostty;
    enableZshIntegration = true;
    settings = {
      font-family = "MesloLGS NF";
      font-size = if pkgs.stdenv.hostPlatform.isDarwin then 14 else 10;
      cursor-style = "block";
      # Ghostty defaults to treating Option as Alt on macOS, which swallows the
      # native dead-key accent composition (option-e then e -> é). Keep Option
      # native so accents work; use ctrl-based bindings for terminal Alt/Meta needs.
      macos-option-as-alt = "false";
      window-padding-x = 24;
      window-padding-y = 24;
      window-decoration = true;
      background-opacity = 1.0;
      background = "1f2528";
      foreground = "c0c5ce";

      palette = [
        "0=#1f2528"
        "1=#ec5f67"
        "2=#99c794"
        "3=#fac863"
        "4=#6699cc"
        "5=#c594c5"
        "6=#5fb3b3"
        "7=#c0c5ce"
        "8=#65737e"
        "9=#ec5f67"
        "10=#99c794"
        "11=#fac863"
        "12=#6699cc"
        "13=#c594c5"
        "14=#5fb3b3"
        "15=#d8dee9"
      ];
    };
  };

  ssh = {
    enable = true;
    enableDefaultConfig = false;
    includes = [
      (lib.mkIf pkgs.stdenv.hostPlatform.isLinux "/home/${user}/.ssh/config_external")
      (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin "/Users/${user}/.ssh/config_external")
    ];
    settings = {
      "github.com" = {
        IdentitiesOnly = true;
        IdentityFile = [
          (
            if pkgs.stdenv.hostPlatform.isDarwin then
              "/Users/${user}/.ssh/id_ed25519"
            else
              "/home/${user}/.ssh/id_ed25519"
          )
        ];
      };
      "blacklodge" = {
        User = "bgyss";
        Port = 24;
        # DSM's OpenSSH 8.2 has no post-quantum KEX; LAN-only host, so silence the warning.
        WarnWeakCrypto = "no";
      };
    };
  };

  tmux = {
    enable = true;
    plugins = with pkgs.tmuxPlugins; [
      vim-tmux-navigator
      sensible
      yank
      prefix-highlight
      {
        plugin = power-theme;
        extraConfig = ''
          set -g @tmux_power_theme 'gold'
        '';
      }
      {
        plugin = resurrect; # Used by tmux-continuum

        # Use XDG data directory
        # https://github.com/tmux-plugins/tmux-resurrect/issues/348
        extraConfig = ''
          set -g @resurrect-dir '$HOME/.cache/tmux/resurrect'
          set -g @resurrect-capture-pane-contents 'on'
          set -g @resurrect-pane-contents-area 'visible'
        '';
      }
      {
        plugin = continuum;
        extraConfig = ''
          set -g @continuum-restore 'on'
          set -g @continuum-save-interval '5' # minutes
        '';
      }
    ];
    terminal = "tmux-256color";
    prefix = "C-x";
    escapeTime = 10;
    historyLimit = 50000;
    extraConfig = ''

      # Default shell
      set-option -g default-shell /run/current-system/sw/bin/zsh

      # Pass extended keys (CSI u / kitty protocol) through to apps, so e.g.
      # Shift+Enter reaches Claude Code instead of being flattened to Enter.
      # Ghostty presents as xterm-256color to tmux, hence the xterm* match.
      set -s extended-keys on
      set -as terminal-features 'xterm*:extkeys'

      # Remove Vim mode delays
      set -g focus-events on

      # Enable full mouse support
      set -g mouse on

      # -----------------------------------------------------------------------------
      # Key bindings
      # -----------------------------------------------------------------------------

      # Unbind default keys
      unbind C-b
      unbind '"'
      unbind %

      # Split panes, vertical or horizontal
      bind-key x split-window -v
      bind-key v split-window -h

      # Move around panes with vim-like bindings (h,j,k,l)
      bind-key -n M-k select-pane -U
      bind-key -n M-h select-pane -L
      bind-key -n M-j select-pane -D
      bind-key -n M-l select-pane -R

      # Smart pane switching with awareness of Vim splits.
      # This is copy paste from https://github.com/christoomey/vim-tmux-navigator
      is_vim="ps -o state= -o comm= -t '#{pane_tty}' \
        | grep -iqE '^[^TXZ ]+ +(\\S+\\/)?g?(view|n?vim?x?)(diff)?$'"
      bind-key -n 'C-h' if-shell "$is_vim" 'send-keys C-h'  'select-pane -L'
      bind-key -n 'C-j' if-shell "$is_vim" 'send-keys C-j'  'select-pane -D'
      bind-key -n 'C-k' if-shell "$is_vim" 'send-keys C-k'  'select-pane -U'
      bind-key -n 'C-l' if-shell "$is_vim" 'send-keys C-l'  'select-pane -R'
      tmux_version='$(tmux -V | sed -En "s/^tmux ([0-9]+(.[0-9]+)?).*/\1/p")'
      if-shell -b '[ "$(echo "$tmux_version < 3.0" | bc)" = 1 ]' \
        "bind-key -n 'C-\\' if-shell \"$is_vim\" 'send-keys C-\\'  'select-pane -l'"
      if-shell -b '[ "$(echo "$tmux_version >= 3.0" | bc)" = 1 ]' \
        "bind-key -n 'C-\\' if-shell \"$is_vim\" 'send-keys C-\\\\'  'select-pane -l'"

      bind-key -T copy-mode-vi 'C-h' select-pane -L
      bind-key -T copy-mode-vi 'C-j' select-pane -D
      bind-key -T copy-mode-vi 'C-k' select-pane -U
      bind-key -T copy-mode-vi 'C-l' select-pane -R
      bind-key -T copy-mode-vi 'C-\' select-pane -l
    '';
  };
}
