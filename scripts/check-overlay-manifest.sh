#!/usr/bin/env bash
# Verify overlays/updates.json is internally consistent with the overlay tree.
# Run standalone (`scripts/check-overlay-manifest.sh`) or from `nix flake check`
# (the `overlays-manifest` check passes the flake source as $1).
#
# Enforces the §5.2 invariant from docs/config-survey-2026-07.md: the manifest
# and the overlay tree can never silently diverge. Fails (non-zero) on any of:
#   * updates.json is not valid JSON
#   * an overlays/*.nix file is in neither packages[] nor skip[]
#   * a manifest-referenced overlay/skip file does not exist on disk
#   * a package's current_version string does not appear in its overlay file
#   * a pinned_inputs[] entry is missing a required agent field
#   * an inputs{} entry is missing both cadence_hours and on_demand:true
set -euo pipefail

ROOT="${1:-$(git rev-parse --show-toplevel)}"
MANIFEST="$ROOT/overlays/updates.json"
OVERLAYS="$ROOT/overlays"

fail=0
err() {
  printf 'FAIL: %s\n' "$1" >&2
  fail=1
}

# 1. Valid JSON.
if ! jq empty "$MANIFEST" 2>/dev/null; then
  echo "FAIL: overlays/updates.json is not valid JSON" >&2
  exit 1
fi

# 2 + 3. Coverage: every *.nix overlay is listed exactly once; every listed
# file exists.
mapfile -t on_disk < <(find "$OVERLAYS" -maxdepth 1 -name '*.nix' -exec basename {} \; | sort)
mapfile -t listed < <(
  jq -r '(.packages[].overlay | sub("overlays/"; "")), .skip[].file' "$MANIFEST" | sort -u
)

for f in "${on_disk[@]}"; do
  found=0
  for l in "${listed[@]}"; do [[ "$f" == "$l" ]] && found=1 && break; done
  [[ $found -eq 1 ]] || err "overlay $f is in neither packages[] nor skip[] of updates.json"
done

for l in "${listed[@]}"; do
  [[ -f "$OVERLAYS/$l" ]] || err "updates.json references overlays/$l which does not exist"
done

# 4. Each package's current_version must appear verbatim in its overlay file.
while IFS=$'\t' read -r name overlay ver; do
  file="$ROOT/$overlay"
  [[ -f "$file" ]] || { err "package '$name' overlay $overlay missing"; continue; }
  grep -qF "$ver" "$file" \
    || err "package '$name' current_version '$ver' not found in $overlay (manifest/tree drift)"
done < <(jq -r '.packages[] | [.name, .overlay, .current_version] | @tsv' "$MANIFEST")

# 4b. bump-overlays updates a prebuilt package by replacing its one
# `version = "<current_version>"`; with several, every bump of it fails.
while IFS=$'\t' read -r name overlay ver; do
  [[ -f "$ROOT/$overlay" ]] || continue
  n="$(grep -oE "version[[:space:]]*=[[:space:]]*\"${ver//./\\.}\"" "$ROOT/$overlay" | wc -l | tr -d ' ')"
  [[ "$n" == 1 ]] || err "package '$name' has $n 'version = \"$ver\"' assignments in $overlay (bump-overlays needs exactly 1)"
done < <(jq -r '.packages[] | select(.update_type // "" | startswith("prebuilt-")) | [.name, .overlay, .current_version] | @tsv' "$MANIFEST")

# 5. Frozen-input tracking: each pinned_inputs[] entry needs the agent fields
# so a freeze is a decision with an exit, not silent drift (F3 / §5.2).
while IFS=$'\t' read -r name missing; do
  [[ -z "$missing" ]] || err "pinned_inputs '$name' missing required field(s): $missing"
done < <(
  jq -r '
    (.pinned_inputs // [])[]
    | . as $e
    | [ "unpin_when", "risk", "last_verified", "rollback_hint" ]
      | map(select($e[.] == null))
      | [ $e.name, join(",") ] | @tsv
  ' "$MANIFEST" | awk -F'\t' '$2 != ""'
)

# 5b. Every pinned_inputs[] entry must also carry a non-empty unpin_ref — the
# machine-readable target ref that `prepare`'s attempt_unpin rewrites
# flake.nix to and verifies in a throwaway worktree. Without it a pin gets no
# retry at all (attempt_unpin logs and returns 1, silently, forever).
while IFS=$'\t' read -r name; do
  [[ -z "$name" ]] || err "pinned_inputs '$name' missing required field: unpin_ref"
done < <(
  jq -r '
    (.pinned_inputs // [])[]
    | select((.unpin_ref // "") == "")
    | .name
  ' "$MANIFEST"
)

# 6. Input cadence: each .inputs entry needs cadence_hours (int) or on_demand.
while IFS= read -r name; do
  [[ -z "$name" ]] && continue
  ok="$(jq -r --arg n "$name" '
    .inputs[$n] as $e
    | (($e.cadence_hours|type=="number") or ($e.on_demand==true))' "$MANIFEST")"
  [[ "$ok" == "true" ]] || err "inputs '$name' needs cadence_hours (number) or on_demand:true"
done < <(jq -r '(.inputs // {}) | keys[]' "$MANIFEST")

# 7. cadence_hours, when present, must be a positive integer. An absent value
# means "daily" (the default in scripts/update-probe.sh). A malformed one
# would silently disable bumping for that package, so it is a hard error.
#
# Validate the JSON TYPE in jq, not the rendered text in bash: `"168"` as a
# string interpolates identically to the integer 168, so a bash regex on
# \(.cadence_hours) silently accepts it. This mirrors the existing inputs{}
# cadence check above, which already uses type=="number".
while IFS=$'\t' read -r name cadence; do
  [[ -z "$name" ]] && continue
  err "package '$name' has invalid cadence_hours '$cadence' (want a positive integer)"
done < <(jq -r '
  .packages[]
  | select(has("cadence_hours"))
  | select(
      (.cadence_hours | type) != "number"
      or .cadence_hours <= 0
      or (.cadence_hours | floor) != .cadence_hours
    )
  | "\(.name)\t\(.cadence_hours)"' "$MANIFEST")

# 8. Every pinned package must have a health assertion (or an explicit skip),
# so adding a package to the manifest cannot silently ship without a smoke
# test (Task 5 / post-activate-health.sh).
HEALTH="$ROOT/overlays/health-checks.json"
if [[ ! -f "$HEALTH" ]]; then
  err "overlays/health-checks.json is missing"
else
  if ! jq empty "$HEALTH" 2>/dev/null; then
    err "overlays/health-checks.json is not valid JSON"
  else
    while read -r name; do
      [[ -z "$name" ]] && continue
      n="$(jq -r --arg n "$name" '[.assertions[] | select(.package==$n)] | length' "$HEALTH")"
      if [[ "$n" == "0" ]]; then
        err "package '$name' has no entry in overlays/health-checks.json (add a command+version_regex, or a skip with a reason)"
      fi
    done < <(jq -r '.packages[].name' "$MANIFEST")
    # And no assertion may name a package that is not pinned.
    while read -r name; do
      [[ -z "$name" ]] && continue
      n="$(jq -r --arg n "$name" '[.packages[] | select(.name==$n)] | length' "$MANIFEST")"
      if [[ "$n" == "0" ]]; then
        err "health-checks.json references unknown package '$name'"
      fi
    done < <(jq -r '.assertions[].package' "$HEALTH")
  fi
fi

if [[ $fail -ne 0 ]]; then
  echo "overlay manifest consistency: FAILED" >&2
  exit 1
fi
echo "overlay manifest consistency: OK"
