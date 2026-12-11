# beads overlay – package bd CLI from gastownhall/beads

final: prev:

let
  inherit (final)
    buildGo127Module
    fetchFromGitHub
    lib
    sqlite
    icu
    ;
  version = "1.4.0";
  src = fetchFromGitHub {
    owner = "gastownhall";
    repo = "beads";
    rev = "v${version}";
    hash = "sha256-dKmS7r0yerq1fa6VSurdg9tTj+e+GkpM4kUP9UY0NY8=";
  };
in
{
  beads = buildGo127Module {
    pname = "beads";
    inherit version src;

    subPackages = [ "cmd/bd" ];
    modRoot = ".";
    vendorHash = "sha256-EKJ2KKjy4g/guiLqg3eBThklPtzQauyY7ohr2SupBSA=";

    buildInputs = [
      sqlite
      icu
    ];
    preBuild = ''
      export CGO_ENABLED=1
    '';

    # Tests require git in the sandbox
    doCheck = false;

    ldflags = [
      "-s"
      "-w"
      "-X main.Build=${version}"
    ];

    meta = with lib; {
      description = "Dependency-aware issue tracker CLI";
      homepage = "https://github.com/gastownhall/beads";
      license = licenses.asl20;
      mainProgram = "bd";
      platforms = platforms.unix;
    };
  };
}
