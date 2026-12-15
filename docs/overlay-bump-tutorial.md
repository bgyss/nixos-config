# Overlay Bump Tutorial

This repo pins ~16 overlays to specific upstream versions (see
`overlays/updates.json`). Keeping them current has three tiers of
automation — knowing which tier a package is in tells you which command to
reach for.

## The three tiers

1. **Detection only, everything** — `nix run .#check` (read-only) probes
   every pinned overlay and every cadence-gated flake input, and prints
   what's outdated. Nothing is ever changed by this command.
2. **Detection + application, mechanical subset** — `nix run .#bump-overlays`
   actually applies the bump for the overlays where doing so is a pure,
   verifiable value substitution: fetch a new hash, substitute a literal
   version/hash string, verify with a scoped `nix build`, commit. In scope
   today: **claude-code, codex-openai, uv, trailbase, igir, dcg, bombadil,
   aws-cdk-cli, mise** (prebuilt binaries), and **beads, c4, hey-cli**
   (Go-source overlays; one extra automated step to resolve `vendorHash`
   from a build-error probe). `go` is no longer in this tier — see below.
3. **Detection automated, application manual** — everything else:
   **yt-dlp/yt-dlp-ejs** (needs human review of `curl_cffi` version bounds
   in release notes), **ngrok** (its overlay declares a separate `version =
   "X";` per platform block rather than one shared value — six matches, not
   one — so `bump-overlays` *attempts* it, but `bump_version_string()`'s
   safety net requires exactly one match, correctly rejects the substitution,
   and reverts the file cleanly via `git checkout --`; it shows up under
   "Failed", not "Skipped". No structured single-URL data exists to fix this
   without restructuring the overlay itself). For these, follow
   `docs/overlay-update-routine.md` by hand.

**Source-override overlays are automated too** (tmux, btop, llama-cpp,
tmux-resurrect — `update_type: "source-override"`): `bump-overlays` substitutes
the version and the tag (`tag_prefix` + version) or rev, then resolves each
fixed-output hash (`hash`, and `npmDepsHash` when present) by blanking it and
reading `got:` out of the build error. A package whose attribute path differs
from its manifest name sets `"attr"` (tmux-resurrect: `tmuxPlugins.resurrect`).
`llama-cpp` is weekly (`cadence_hours: 168`; it tracks stable `vX.Y.Z` tags, not the per-commit `b<N>` pre-releases)
and compiles, so it is the slowest bump. Anything beyond literal substitution
— a patch that stops applying, a new configure flag (tmux 3.8 needed
`--disable-jemalloc`), a moved `npmRoot` — fails verification and goes through
the normal quarantine → escalation path.

**`go` is untracked by any tier as of 2026-09.** `overlays/55-go.nix` now
sets `go` to `go_1_27` (and defines `buildGo127Module`) pulled from the `nixpkgs-master`
flake input (see `masterPkgs` in `modules/shared/default.nix`, the same
mechanism `llama-cpp`/`aegisub`/`yt-dlp-master` already use), instead of
`overrideAttrs`-ing `go_1_26`'s prebuilt binary forward. That prior approach
broke across the 1.26→1.27 boundary: nixpkgs' `go_1_26` derivation carries
patches (e.g. `go_no_vendor_checks`) hand-fitted to 1.26's source layout,
and they failed to apply against 1.27's source, which in turn broke every
`buildGoModule` package in the config (kubectl, rclone, terraform,
pocketbase, jjui, hey-cli). `go` has no `overlays/updates.json` `packages[]`
entry and no `health-checks.json` assertion — like `yt-dlp-master`, it
floats automatically with the `nixpkgs-master` weekly cadence, so
`bump-overlays`/`prepare` never need to touch it, and the quarantine ledger
can't pin or roll it back. `buildGoModule` itself is left stock so nixpkgs' own Go
packages (kubectl, rclone, ...) still substitute from cache.nixos.org; only the overlay
packages whose `go.mod` needs Go >= 1.27 (c4, beads, hey-cli) use `final.buildGo127Module`.
New Go overlays failing with `go.mod requires go >= 1.27` should do the same. Once the pinned `nixpkgs` input grows a
`go_1_27` attribute of its own, switch `overlays/55-go.nix` to `prev.go_1_27`
and drop the `nixpkgs-master` plumbing.

## Day-to-day usage

```bash
nix run .#bump-overlays -- --dry-run   # preview: what would be bumped, no writes
nix run .#bump-overlays                # apply — one commit per successfully bumped package
git log --oneline -5                   # review what landed
nix run .#build-switch                 # actually switch the running system to the new binaries
```

`bump-overlays`'s own verification (`nix build
.#darwinConfigurations.garmonbozia.pkgs.PACKAGE` — the live system's package
set, so the result is reused by the next system build) only proves the
package builds — it does **not** switch your running system. Run `nix run .#build-switch` afterward
to actually pick up the new binaries, same as after any other overlay
change.

`--only <name>[,<name>...]` restricts a run to specific packages, e.g. `nix
run .#bump-overlays -- --only uv,aws-cdk-cli`.

## When it reports a skip or a failure

- **Skipped** — the package's `update_type` isn't in the automated subset
  (tier 3 above). The summary line names the package and points here. Follow
  the matching recipe in `docs/overlay-update-routine.md`.
- **Failed** — something in the mechanical path itself broke: a hash fetch
  404'd, the version-substitution safety net found zero or more than one
  match (it never guesses), or the verification build failed. The script
  reverts that package's overlay file with `git checkout --` before moving
  to the next package, so a failure never leaves a half-edited file behind
  and never blocks other packages in the same run. Re-run with `--only
  <name>` after investigating, or fall back to the manual routine for that
  one package.

The go-source path (beads, c4, hey-cli) has been tested against fixtures but
not yet exercised end-to-end against a real outdated package (none has gone
outdated since this tool was built) — so `resolve_vendor_hash()`, the GitHub
full-SHA fetch, and the final verify build have never all run together
against live upstream data. The first time one of these three does go
outdated, run it supervised — `nix run .#bump-overlays -- --only <name>` —
and watch the output, rather than trusting it blind in a larger batch run.

## Extending the automation later

A package can move from "manual" (tier 3) to "mechanical" (tier 2) once its
overlay file has exactly one `version = "X";` assignment (plus exactly one
`hash =`/`sha256 =` field per platform) — the invariant
`bump_version_string()`'s safety net checks. Note that `update_type` alone
isn't sufficient: it only gates whether `bump-overlays` *attempts* a
package, not whether the attempt succeeds. ngrok's `update_type` already
matches the mechanical set, but its overlay still declares 6 separate
`version = "3.39.10";` assignments (one per platform block) rather than one
shared value, so every attempt fails the single-match check. Moving it to
tier 2 in practice would mean refactoring `overlays/20-ngrok.nix` to a
single shared `version` (as trailbase/igir/dcg already do), not an
`updates.json` change.

## Relationship to the daily launchd job

The daily `nixos-auto-update` launchd agent runs `bump-overlays` (no
`--mechanical-only` flag — that exclusion was removed once go-source bumps
gained their own cadence gating) **before** `prepare`, as the first step of
`scheduled-check --propose-only`. Details that differ from a manual
`nix run .#bump-overlays`:

- **Go-source packages are included, cadence-gated instead of excluded.**
  `beads`, `c4`, and `hey-cli` are attempted like any other package, subject
  to the quarantine gate and each package's `cadence_hours` in
  `overlays/updates.json`. `c4` and `hey-cli` declare `cadence_hours: 168`
  (weekly) because they're commit-tracked with no upstream releases — a daily
  bump would chase branch HEAD with nothing gating it; `beads` follows the
  default daily cadence like the mechanical tier.
- **Ordering.** The bump runs first so that, if `prepare` then finds a flake
  input due, its build already covers the bumped overlays. `scheduled-check`
  also runs a full `darwinConfigurations.<host>.system` build itself as a
  final evidence step whenever anything moved — `bump-overlays`' own build is
  scoped to one package and won't catch a system-level eval error or file
  collision. Every revision the daily job proposes has been built.
- **Locking.** `bump-overlays` takes the same state lock as `prepare` and
  exits **2** on contention, so a manual run and the scheduled run can never
  interleave. Exit **3** means `overlays/` had uncommitted changes; exit **1**
  means at least one package failed to bump (the rest still committed).
- **Escalation.** Up to 3 packages freshly quarantined this run get a
  budgeted headless Claude repair session (`scripts/escalate.sh`) before
  `prepare` runs — see `docs/self-healing-updates.md` for the token brakes.
- **Notifications.** A healthy day is silent. A package newly promoted to
  `frozen`, a Claude repair landing, or a build/health-check failure each
  notify — see `docs/self-healing-updates.md`.

Unlike the earlier propose-only design, the job **does now activate**: after
a successful `--propose-only` build, the same launchd script runs
`scheduled-check --activate-only <sha>`, which switches the system, runs the
post-activation health check, and rolls back + quarantines on failure. See
`docs/self-healing-updates.md` for the full pipeline and how to run a
propose-only pass by hand.
