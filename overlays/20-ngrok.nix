# ngrok overlay – bump to 3.39.12 until nixpkgs catches up

final: prev:

let
  inherit (prev)
    fetchurl
    lib
    stdenv
    unzip
    ;

  versions = {
    "linux-386" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-386.tgz";
      sha256 = "sha256-hvD9LiQEE4eOQFo/U9WR/fpjSjwi+hghT0VqDYuaaqQ=";
    };
    "linux-amd64" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz";
      sha256 = "sha256-Ue1+YkMgRcYJeoSjv8Wmx6bN3n9t6hT6/bF1NLMkmbU=";
    };
    "linux-arm" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-arm.tgz";
      sha256 = "sha256-7Hdmf+TkMYFtiBSxkiY72AUF+EsU0hdP/N/QNUCG3Co=";
    };
    "linux-arm64" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-arm64.tgz";
      sha256 = "sha256-1mDhsxD8ty4Oe+zkxPFFmiqVYoExwAzjFZnt6kg0NGs=";
    };
    "darwin-amd64" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-darwin-amd64.zip";
      sha256 = "sha256-iKt7TKEZxqgMtpFiO5s8Y2kGv0ipCWv12cGrNMCDr0U=";
    };
    "darwin-arm64" = {
      version = "3.39.14";
      url = "https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-darwin-arm64.zip";
      sha256 = "sha256-z5SWJVguQKmzO/GK85bP3qselbH8Akbb/lREfgH5er8=";
    };
  };

  arch =
    if stdenv.hostPlatform.isi686 then
      "386"
    else if stdenv.hostPlatform.isx86_64 then
      "amd64"
    else if stdenv.hostPlatform.isAarch32 then
      "arm"
    else if stdenv.hostPlatform.isAarch64 then
      "arm64"
    else
      throw "ngrok: unsupported architecture ${stdenv.hostPlatform.system}";

  os =
    if stdenv.hostPlatform.isLinux then
      "linux"
    else if stdenv.hostPlatform.isDarwin then
      "darwin"
    else
      throw "ngrok: unsupported OS ${stdenv.hostPlatform.system}";

  versionInfo = lib.attrByPath [
    "${os}-${arch}"
  ] (throw "ngrok: unsupported platform ${os}-${arch}") versions;

  isZip = lib.hasSuffix ".zip" versionInfo.url;
in
{
  # nixpkgs' own by-name/ng/ngrok derivation pins bin.ngrok.com URLs that
  # serve a RAW binary (no extension), so its unpackPhase is just
  # `cp $src ngrok`. This overlay pins the older bin.equinox.io CDN instead
  # (see the header comment), whose URLs are REAL .tgz/.zip archives — so
  # inheriting that `cp`-only unpackPhase installed the archive itself as
  # "ngrok", producing an unexecutable zip/tar blob (`ngrok version` fails
  # with "Exec format error"). Both formats extract to a flat top-level
  # `ngrok` file (verified: `unzip -l` on the darwin-arm64 .zip shows a
  # single `ngrok` entry, no subdirectory), so replacing just the unpack
  # step — while keeping the parent's buildPhase (chmod +x) and installPhase
  # (install -D ngrok $out/bin/ngrok) — is enough; no hash changes needed.
  ngrok = prev.ngrok.overrideAttrs (old: {
    inherit (versionInfo) version;
    src = fetchurl { inherit (versionInfo) url sha256; };
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ lib.optionals isZip [ unzip ];
    unpackPhase = ''
      runHook preUnpack
      if [[ "$src" == *.zip ]]; then
        unzip -q "$src"
      else
        tar xzf "$src"
      fi
      runHook postUnpack
    '';
  });
}
