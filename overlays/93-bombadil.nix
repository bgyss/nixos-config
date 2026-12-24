# bombadil – property-based testing for web and terminal UIs (Antithesis).
# Prebuilt release binary; no nixpkgs package exists. Upstream ships a raw
# executable per platform (no archive, no x86_64-darwin build).
# https://github.com/antithesishq/bombadil

final: prev:

let
  inherit (prev) fetchurl lib stdenvNoCC;

  version = "0.9.0";
  base = "https://github.com/antithesishq/bombadil/releases/download/v${version}";

  versions = {
    "aarch64-darwin" = {
      url = "${base}/bombadil-aarch64-darwin";
      sha256 = "sha256-AyqJmCKQ5BcPBO9yO4dz1FLq57GOAO63x777OhIJqDc=";
    };
    "aarch64-linux" = {
      url = "${base}/bombadil-aarch64-linux";
      sha256 = "sha256-jjIDtg3QckNjc7CH5tbaiJRgBSoLFz73VACgUb+9i6c=";
    };
    "x86_64-linux" = {
      url = "${base}/bombadil-x86_64-linux";
      sha256 = "sha256-jF1KKWOihWkx8yUWMMVie4tehM0cXwLwGY9tsjwAt6Q=";
    };
  };

  versionInfo = lib.attrByPath [
    stdenvNoCC.hostPlatform.system
  ] (throw "bombadil: unsupported platform ${stdenvNoCC.hostPlatform.system}") versions;
in
{
  bombadil = stdenvNoCC.mkDerivation {
    pname = "bombadil";
    inherit version;

    src = fetchurl { inherit (versionInfo) url sha256; };

    dontUnpack = true;
    dontConfigure = true;
    dontBuild = true;

    installPhase = ''
      install -Dm755 $src $out/bin/bombadil
    '';

    meta = with lib; {
      description = "Property-based testing for web and terminal UIs";
      homepage = "https://github.com/antithesishq/bombadil";
      license = licenses.mit;
      platforms = builtins.attrNames versions;
      mainProgram = "bombadil";
    };
  };
}
