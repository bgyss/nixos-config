#!/usr/bin/env bash
# Post-activation smoke check (spec §3). Exit 0 = keep this generation,
# exit 1 = the caller should roll back.
#
# The load-bearing assertion is the VERSION COMPARISON, not exit status: an
# overlay that silently pins the wrong artifact still produces a binary that
# runs fine, and only a version match catches it.
#
# Deliberately does NOT re-run `nix flake check` — that already gated the build.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST="$REPO/overlays/updates.json"
ASSERTIONS="$REPO/overlays/health-checks.json"
# Fixed resolution order for "is this the artifact THIS activation shipped":
# the activated system closure first, then the user's home-manager/nix
# profile. Deliberately NOT ambient PATH — a Homebrew cask (or anything else
# installed outside Nix) can shadow a nix-managed binary of the same name on
# PATH, and this check's whole purpose is "did the closure ship the right
# version", which a PATH-shadowed binary can never confirm no matter what
# this activation actually built. --bin-dirs lets tests point this at stub
# directories instead of real system paths.
BIN_DIRS="/run/current-system/sw/bin:${HOME:-/var/empty}/.nix-profile/bin"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --manifest)   MANIFEST="$2"; shift 2 ;;
    --assertions) ASSERTIONS="$2"; shift 2 ;;
    --bin-dirs)   BIN_DIRS="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

# Resolve <name> to an absolute path inside BIN_DIRS, in order. Prints the
# path and returns 0 on a hit; returns 1 (nothing printed) when the binary is
# in neither directory, and the caller falls back to letting `bash -c`
# resolve it off ambient PATH — documented fallback, not a silent one.
resolve_bin() {
  local name="$1" dir
  local IFS=:
  for dir in $BIN_DIRS; do
    [[ -x "$dir/$name" ]] && { printf '%s' "$dir/$name"; return 0; }
  done
  return 1
}

failures=0

# ── Package version assertions ─────────────────────────────────────────────
# NOTE: deliberately NOT using `jq -r '... | @tsv'` here — @tsv escapes
# backslashes in its output, which corrupts every version_regex containing
# `\.` (i.e. all of them). Instead each assertion is emitted as one compact
# JSON object per line and its fields are re-extracted with jq, so escaping
# round-trips correctly.
while IFS= read -r row; do
  [[ -z "$row" ]] && continue
  pkg="$(jq -r '.package // ""' <<<"$row")"
  cmd="$(jq -r '.command // ""' <<<"$row")"
  regex="$(jq -r '.version_regex // ""' <<<"$row")"
  tmo="$(jq -r '.timeout // 20' <<<"$row")"
  skip="$(jq -r '.skip // ""' <<<"$row")"
  [[ -z "$pkg" ]] && continue

  if [[ -n "$skip" && "$skip" != "null" ]]; then
    echo "SKIP: $pkg ($skip)"
    continue
  fi

  expected="$(jq -r --arg n "$pkg" '.packages[] | select(.name==$n) | .current_version' "$MANIFEST")"

  # Resolve the command's binary out of the activated closure rather than
  # ambient PATH (see BIN_DIRS above), so a shadowing cask/Homebrew/other
  # install of the same name can't make this pass or fail on the wrong
  # artifact. Only the first word is treated as the binary name; the rest of
  # the command string (args) is passed through unchanged.
  binname="${cmd%%[[:space:]]*}"
  if resolved="$(resolve_bin "$binname")"; then
    if [[ "$cmd" == *[[:space:]]* ]]; then
      cmd="$resolved ${cmd#*[[:space:]]}"
    else
      cmd="$resolved"
    fi
  fi
  # `timeout` comes from coreutils, which is in this config's systemPackages.
  # Without it a wedged binary would hang the whole daily run.
  out="$(timeout "${tmo:-20}" bash -c "$cmd" 2>&1)"; rc=$?
  if [[ $rc -ne 0 ]]; then
    echo "FAIL: $pkg — '$cmd' exited $rc: $(printf '%s' "$out" | head -1)" >&2
    failures=$((failures + 1))
    continue
  fi

  # Use bash's own ERE matching (not `grep -oE`) so we can pull out capture
  # group 1 specifically. `grep -oE` prints the whole match, which is wrong
  # whenever the regex has literal text outside the group (e.g. llama-cpp's
  # "version: ([0-9]+)" — grep would yield "version: 10375", not "10375",
  # and that literal prefix would then never equal the manifest's bare
  # version string, false-failing the health check on every activation).
  if [[ "$out" =~ $regex ]]; then
    # Prefer capture group 1 if the regex has one; some assertions (e.g.
    # go's) have no group at all, so fall back to the whole match.
    observed="${BASH_REMATCH[1]:-${BASH_REMATCH[0]}}"
  else
    observed=""
  fi
  if [[ -z "$observed" ]]; then
    echo "FAIL: $pkg — version_regex matched nothing in: $(printf '%s' "$out" | head -1)" >&2
    failures=$((failures + 1))
    continue
  fi

  # A loose regex (c4/hey-cli, whose current_version is a 0-unstable-<date>
  # string no binary reports) can only prove the binary runs. Treat a
  # non-version-shaped expectation as "ran successfully is enough".
  if [[ "$expected" == 0-unstable-* ]]; then
    echo "OK: $pkg (runs; version not self-reported)"
    continue
  fi

  # EXACT equality, deliberately not a substring test. Substring matching
  # false-passes on any prefix relationship, and this manifest has live cases:
  # mise and yt-dlp pin date-shaped versions where the day component varies in
  # width, so expected 2026.7.1 would "match" observed 2026.7.14 — two
  # different releases. Ditto tmux 3.7 vs 3.7b. This check is the sole gate
  # deciding whether to roll back an activated system; it cannot be loose.
  if [[ "$observed" != "$expected" ]]; then
    echo "FAIL: $pkg — expected version '$expected', binary reports '$observed'" >&2
    failures=$((failures + 1))
    continue
  fi

  echo "OK: $pkg ($observed)"
done < <(jq -c '.assertions[]' "$ASSERTIONS")

# ── launchd agents/daemons ────────────────────────────────────────────────
# `launchctl list <label>` exits non-zero when the label is not loaded, which
# is exactly the "activation unloaded my agent and never brought it back" case.
while read -r label; do
  [[ -z "$label" ]] && continue
  if launchctl list "$label" >/dev/null 2>&1; then
    echo "OK: launchd $label loaded"
  else
    echo "FAIL: launchd $label not loaded" >&2
    failures=$((failures + 1))
  fi
done < <(jq -r '.agents[]?' "$ASSERTIONS")

# ── Warn-only checks ──────────────────────────────────────────────────────
# Things that can break after an activation but that a rollback would not
# fix, so they must never fail the check. Canonical case: AeroSpace's macOS
# Accessibility grant is keyed to its nix store path, so any rebuild that
# moves the path leaves the server running but refusing connections until
# the user re-grants it by hand. Each failure prints a `WARN:` line, which
# scheduled-check turns into a notification. Retries give a just-restarted
# launchd agent time to come up.
while IFS= read -r row; do
  [[ -z "$row" ]] && continue
  name="$(jq -r '.name // ""' <<<"$row")"
  cmd="$(jq -r '.command // ""' <<<"$row")"
  tmo="$(jq -r '.timeout // 10' <<<"$row")"
  attempts="$(jq -r '.attempts // 1' <<<"$row")"
  interval="$(jq -r '.interval // 3' <<<"$row")"
  hint="$(jq -r '.hint // "check failed"' <<<"$row")"
  [[ -z "$name" || -z "$cmd" ]] && continue

  binname="${cmd%%[[:space:]]*}"
  if resolved="$(resolve_bin "$binname")"; then
    if [[ "$cmd" == *[[:space:]]* ]]; then
      cmd="$resolved ${cmd#*[[:space:]]}"
    else
      cmd="$resolved"
    fi
  fi

  ok=0 out=""
  for ((i = 1; i <= attempts; i++)); do
    if out="$(timeout "$tmo" bash -c "$cmd" 2>&1)"; then ok=1; break; fi
    (( i < attempts )) && sleep "$interval"
  done
  if [[ $ok -eq 1 ]]; then
    echo "OK: $name"
  else
    echo "WARN: $name — $hint (last output: $(printf '%s' "$out" | head -1))"
  fi
done < <(jq -c '.warn_checks[]?' "$ASSERTIONS")

if [[ $failures -gt 0 ]]; then
  echo "FAILED: $failures health assertion(s)" >&2
  exit 1
fi
echo "health: all assertions passed"
