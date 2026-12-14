{ pkgs }:

let
  inherit (pkgs) stdenv;
  inherit (pkgs.lib) optionals;
in
with pkgs;
[
  # General packages for development and system management
  alacritty
  aspell
  aspellDicts.en
  autojump
  autossh
  bash
  bash-completion
  bat
  beads
  binaryen
  pkgsCross.mingwW64.buildPackages.gcc # x86_64-w64-mingw32-gcc
  browsh
  btop
  coreutils
  deno
  difftastic
  direnv
  dust
  eza
  gcc
  gh
  ghidra
  (lib.lowPrio glslang) # spirv-diff collides with spirv-tools
  hcloud
  just
  jujutsu
  jjui
  dcg
  bombadil # property-based testing for web/terminal UIs (overlays/93-bombadil.nix)
  killall
  lean4
  ncdu
  fastfetch
  nix-prefetch-git # should this be installed by default
  nix-prefetch-github
  ngrok
  nix-direnv
  mise
  openssh
  pixi
  pocketbase
  spirv-headers
  spirv-tools
  sqlite
  uv
  vulkan-headers
  vulkan-loader
  vulkan-tools
  wget
  zip

  # buildroot stuff
  gnupatch
  findutils
  e2fsprogs
  flock

  # Emulation
  qemu
  dosbox-staging
  igir
  # mesen  # disabled: depends on dotnet which depends on Swift (build failure)
  scummvm

  # Encryption and security tools
  age
  age-plugin-yubikey
  gnupg
  libfido2
  semgrep

  # Cloud-related tools and SDKs
  aws-cdk-cli
  kubectl
  rclone
  terraform

  # Docker tools
  docker-client
  docker-compose
  docker-buildx
  docker-credential-helpers

  # Media-related packages
  aegisub
  emacs-all-the-icons-fonts
  dejavu_fonts
  ffmpeg-full
  fd
  font-awesome
  hack-font
  iina
  imagemagick
  noto-fonts
  meslo-lgs-nf

  # Node.js development tools
  nodejs_24
  bun

  # development tools
  clang-tools
  cmake-master
  devenv
  nixd
  ruff
  rustup
  verilator
  iverilog

  # golang
  c4
  go
  gox

  # odln
  odin

  # OCR
  tesseract

  # Text and terminal utilities
  pandoc
  tectonic
  typst
  wkhtmltopdf # HTML -> PDF conversion (used as a pandoc --pdf-engine)
  zsh
  htop
  hunspell
  iftop
  jq
  ripgrep
  tree
  tmux
  unzip
  _7zip-zstd-rar # 7-Zip fork with zstd, brotli, lz4 codecs + RAR support (provides 7z)
  zsh-powerlevel10k
  pv
  glances

  # Media players
  # mpv  # disabled: depends on Swift which fails to build on aarch64-darwin
  # spotify  # disabled: upstream download rate-limited (429), re-enable later

  # Media tools
  # From nixpkgs-master, not the pinned nixpkgs — yt-dlp must ship with a
  # matching curl_cffi/curl-impersonate or every download fails. See the long
  # comment in modules/shared/default.nix.
  yt-dlp-master
  gallery-dl
  mediainfo
  asciinema
  asciinema-agg

  # Python packages
  python314
  python314Packages.huggingface-hub # huggingface cli
  python314Packages.llm # llm cli util from datasette
  python314Packages.anthropic # anthropic
  python314Packages.openai # openai cli
  python314Packages.virtualenv # globally install virtualenv
  python314Packages.git-filter-repo # git filter repo
  python314Packages.tiktoken # tiktoken
  python314Packages.reportlab # PDF generation library
  python314Packages.weasyprint # HTML/CSS -> PDF conversion (used as a pandoc --pdf-engine)
  python314Packages.cocotb # coroutine cosimulation testbench for HDL
  python314Packages.pyyaml # YAML parsing library

  # Qt6 development
  qt6.qtbase
  qt6.qttools
  qt6.qtdeclarative
  qt6.qmake

  # PDF tools
  poppler

  # svg-term
  svg-term-cli

  # AI / machine learning packages
  koboldcpp
  llama-cpp
  lmstudio
  claude-code
  claude-monitor
  codex-openai
  hey-cli
  rea

]
++ optionals stdenv.isDarwin [
  retroarch # prebuilt via overlays/99-retroarch.nix (nixpkgs build is broken on Darwin)
  rpcs3 # prebuilt via overlays/99-rpcs3.nix (nixpkgs is Linux-only)
  shadps4 # prebuilt via overlays/99-shadps4.nix (nixpkgs is Linux-only)
  # macOS-specific libraries needed for Rust builds (ring crate, etc.)
  # libiconv  # disabled: Rust now managed by mise, not Nix
  # Note: darwin.apple_sdk.frameworks removed in nixpkgs; frameworks now provided via stdenv
]
++ optionals (!stdenv.isDarwin) [
  # Built through the Python font toolchain (nototools/fontmake/afdko), which is
  # not in the binary cache; macOS ships Apple Color Emoji, so Linux only.
  noto-fonts-color-emoji
  jetbrains-mono
  dolphin-emu
  # bittorrent (use Homebrew cask on Darwin)
  transmission_4
]
