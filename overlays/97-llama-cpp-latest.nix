# Pin llama-cpp ahead of nixpkgs so the `llama`/`llama-server` binaries on PATH
# pick up new model architectures without waiting for a nixpkgs bump.
#
# Upstream versioning (since 2026-11): stable releases are semver tags
# (`vX.Y.Z`, e.g. v1.1.1 == build b12977); the `bNNNNN` tags are per-commit
# pre-releases. This overlay tracks the stable `v` tags, like nixpkgs does
# (updates.json: tag_prefix "v"), and `llama-server --version` reports that
# semver from upstream's CMakeLists.txt, which is what the health check reads.
#
# Bumping needs TWO hashes, both computed against the new tag (bump-overlays
# does this by blanking each and reading the build's `got:` line):
#   - `src.hash`     — fetchFromGitHub source (leaveDotGit, so postFetch can
#                       record the short commit in $out/COMMIT)
#   - `npmDepsHash`  — the web UI's npm lockfile deps.
# The UI's location (`npmRoot`) is inherited from nixpkgs (currently
# ui/apps/chat — it has moved twice: tools/server/webui -> tools/ui ->
# ui/apps/chat). If upstream moves it again before nixpkgs catches up, set
# `npmRoot` here.
#
# Build info: nixpkgs bakes its own LLAMA_BUILD_NUMBER/LLAMA_BUILD_COMMIT
# literals into `cmakeFlags` and `preConfigure` when the base derivation is
# built, before this overrideAttrs runs, so they must be rewritten here or the
# binary reports nixpkgs' build. The commit comes from $out/COMMIT; the build
# number (a git commit count) can't be derived from a shallow fetch, so it is
# 0, upstream's own value for builds outside a git checkout. Informational only.
#
# Tests are force-disabled: nixpkgs' test exclusions target its own base
# version, and against a newer source the check phase runs sandbox-
# incompatible tests (test-download-model needs network; test-generate-models
# loads no backend), which failed `prepare`'s evidence build.
final: prev: {
  llama-cpp = prev.llama-cpp.overrideAttrs (
    old:
    let
      # The base derivation's baked-in build number, read back out of its own
      # cmakeFlags (the only value guaranteed to match what preConfigure embeds).
      oldBuildNumberMatches = builtins.filter (m: m != null) (
        map (final.lib.match "-DLLAMA_BUILD_NUMBER:STRING=([0-9]+)") old.cmakeFlags
      );
      oldBuildNumber = builtins.elemAt (builtins.head oldBuildNumberMatches) 0;
      buildNumber = "0";
    in
    {
      version = "1.1.1";
      src = prev.fetchFromGitHub {
        owner = "ggml-org";
        repo = "llama.cpp";
        tag = "v1.1.1";
        hash = "sha256-ERuZOTZtLuMDDRqMhdE+aR57bFqwZ3S7u1k1RByjzww=";
        leaveDotGit = true;
        postFetch = ''
          git -C "$out" rev-parse --short HEAD > $out/COMMIT
          find "$out" -name .git -print0 | xargs -0 rm -rf
        '';
      };
      doCheck = false;
      npmDepsHash = "sha256-ogXf1Ay3TnCLbkMcXVHdZhxL3PzJdlMT+RyXpcy/Qrw=";
      cmakeFlags = builtins.filter (flag: !(final.lib.hasPrefix "-DLLAMA_BUILD_COMMIT" flag)) (
        map (
          flag:
          if final.lib.hasPrefix "-DLLAMA_BUILD_NUMBER" flag then
            "-DLLAMA_BUILD_NUMBER:STRING=${buildNumber}"
          else
            flag
        ) old.cmakeFlags
      );
      preConfigure =
        builtins.replaceStrings
          [ "LLAMA_BUILD_NUMBER=${oldBuildNumber} " ]
          [ "LLAMA_BUILD_NUMBER=${buildNumber} " ]
          old.preConfigure
        + ''
          cmakeFlagsArray+=("-DLLAMA_BUILD_COMMIT:STRING=$(cat COMMIT)")
        '';
    }
  );
}
