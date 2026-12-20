#!/usr/bin/env bash
set -uo pipefail

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'EOF'
check-all.sh — re-check every tracked Claude-product GitHub issue's open/closed state.

Backend for `/known-issues check-all`.

Reads : <output-dir>/registry-snapshot.tsv  (number<TAB>repo<TAB>tracked_status)
Writes: <output-dir>/check-all-results.tsv  (+ check-all.log) next to the snapshot
Args  : --print-output-dir  create and print the resolved output directory, then
        exit. Run this FIRST and write the snapshot into the directory it names;
        the path is keyed, so it is not guessable from the plugin data root.
Env   : CHECK_ALL_OUTPUT_DIR  use this directory verbatim, unkeyed. An explicit
        caller override — keying is the caller's problem then.

Default output dir:
  <CLAUDE_PLUGIN_DATA>/check-all-output/<state-key>
  (when CLAUDE_PLUGIN_DATA does not name harness-ops, the data directory is
  ~/.claude/plugins/data/harness-ops-<marketplace> for an installed copy, or
  harness-ops-inline outside the plugin cache; <state-key> comes from
  lib/state-key.sh and is <repo-identity>/<worktree-discriminator>).

Exit  : 0  every row was attempted; a row whose lookup failed is a FETCH_FAILED
           row in the results file, not a failure of the run
        1  no snapshot in the output directory
        2  bad argument, gh or jq missing, or no output directory could be resolved
        3  stopped early on a rate limit: the first lookup whose gh error names
           a rate limit, or that the gh seam held (exit 75), ends the run's
           GitHub requests, and that row and every later one is a
           RATE_LIMITED row in the results file

gh runs through lib/gh.sh: every call goes through lib/gh-reads.sh (call log,
conditional requests, shared rate-limit cool-down), except in CI (RUNNER_TEMP
set); GHX_BIN names the CLI binary.
EOF
  exit 0
fi

PRINT_ONLY=0
if [[ "${1:-}" == "--print-output-dir" ]]; then
  PRINT_ONLY=1
  shift
fi
if [[ $# -gt 0 ]]; then
  echo "ERROR: unknown argument: $1 (see --help)" >&2
  exit 2
fi

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "${_sd%/*/*/*}" && pwd)"
unset _sd

plugin_data_id() {
  local parts n marketplace=inline id
  IFS=/ read -ra parts <<<"${1//\\//}"
  n=${#parts[@]}
  if ((n > 4)) && [[ "${parts[n - 5]}" == plugins && "${parts[n - 4]}" == cache &&
    -n "${parts[n - 3]}" && -n "${parts[n - 2]}" && -n "${parts[n - 1]}" ]]; then
    marketplace="${parts[n - 3]}"
  fi
  id="harness-ops@$marketplace"
  printf '%s\n' "${id//[^A-Za-z0-9_-]/-}"
}

seg="${CLAUDE_PLUGIN_DATA:-}"
seg="${seg%[/\\]}"
seg="${seg##*[/\\]}"
if [[ "$seg" == harness-ops || "$seg" == harness-ops-* ]]; then
  DATA_DIR="$CLAUDE_PLUGIN_DATA"
else
  DATA_DIR="$HOME/.claude/plugins/data/$(plugin_data_id "$PLUGIN_ROOT")"
fi
COMPONENT_DIR="$DATA_DIR/check-all-output"

if [[ -n "${CHECK_ALL_OUTPUT_DIR:-}" ]]; then
  OUT_DIR="$CHECK_ALL_OUTPUT_DIR"
else
  STATE_KEY="$(bash "$PLUGIN_ROOT/lib/state-key.sh")"
  if [[ -z "$STATE_KEY" ]]; then
    echo "ERROR: could not derive a state key ($PLUGIN_ROOT/lib/state-key.sh)" >&2
    exit 2
  fi
  OUT_DIR="$COMPONENT_DIR/$STATE_KEY"

  for legacy in registry-snapshot.tsv check-all-results.tsv check-all.log; do
    if [[ -f "$COMPONENT_DIR/$legacy" ]]; then
      echo "NOTE: unkeyed leftover from an older layout, not read: $COMPONENT_DIR/$legacy" >&2
    fi
  done
fi

mkdir -p "$OUT_DIR" || {
  echo "ERROR: could not create the output directory: $OUT_DIR" >&2
  exit 2
}

if [[ $PRINT_ONLY -eq 1 ]]; then
  printf '%s\n' "$OUT_DIR"
  exit 0
fi

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/gh.sh
source "${_sd%/*/*/*}/lib/gh.sh" || exit 2
unset _sd
gh_present || {
  echo "ERROR: gh is required to re-check issues but is not on PATH" >&2
  exit 2
}
command -v jq >/dev/null 2>&1 || {
  echo "ERROR: jq is required to re-check issues but is not on PATH" >&2
  exit 2
}

SNAPSHOT="$OUT_DIR/registry-snapshot.tsv"
OUT="$OUT_DIR/check-all-results.tsv"
LOG="$OUT_DIR/check-all.log"

if [[ ! -f "$SNAPSHOT" ]]; then
  echo "ERROR: snapshot not found: $SNAPSHOT (run --print-output-dir, then write registry-snapshot.tsv into the directory it prints)" >&2
  exit 1
fi

: >"$LOG"
echo "number	repo	tracked_status	current_state	state_reason	closed_at	current_title	transition" >"$OUT"

GH_ERR=$(mktemp "$OUT_DIR/gh-stderr.XXXXXX") || {
  echo "ERROR: could not create a temporary file in the output directory: $OUT_DIR" >&2
  exit 2
}
trap 'rm -f "$GH_ERR"' EXIT

n=0
limited_at=0
total=$(grep -c '' "$SNAPSHOT" | tr -d '\r ')
while IFS=$'\t' read -r number repo tracked || [[ -n "$number" ]]; do
  n=$((n + 1))
  printf '[%d/%d] %s#%s ' "$n" "$total" "$repo" "$number" >>"$LOG"
  if [[ $limited_at -gt 0 ]]; then
    echo "RATE_LIMITED (not sent)" >>"$LOG"
    printf '%s\t%s\t%s\t\t\t\t\tRATE_LIMITED\n' "$number" "$repo" "$tracked" >>"$OUT"
    continue
  fi
  result=$(gh issue view "$number" --repo "$repo" --json state,stateReason,closedAt,title 2>"$GH_ERR")
  rc=$?
  cat "$GH_ERR" >>"$LOG"
  if [[ $rc -eq 75 ]] || { [[ -z "$result" ]] && grep -qi 'rate limit' "$GH_ERR"; }; then
    limited_at=$n
    echo "RATE_LIMITED (stopping: no later row is sent to GitHub)" >>"$LOG"
    printf '%s\t%s\t%s\t\t\t\t\tRATE_LIMITED\n' "$number" "$repo" "$tracked" >>"$OUT"
    continue
  fi
  if [[ -z "$result" ]]; then
    echo "FETCH_FAILED" >>"$LOG"
    printf '%s\t%s\t%s\t\t\t\t\tFETCH_FAILED\n' "$number" "$repo" "$tracked" >>"$OUT"
    continue
  fi
  IFS=$'\x1f' read -r state reason closed title < <(
    jq -r '[.state, .stateReason, .closedAt, .title] | map(. // "" | gsub("[\t\r\n\u001f]"; " ")) | join("\u001f")' <<<"$result" | tr -d '\r'
  )
  if [[ "$tracked" == "open" && "$state" == "CLOSED" ]]; then
    transition="OPEN->CLOSED"
  elif [[ "$tracked" == "closed" && "$state" == "OPEN" ]]; then
    transition="CLOSED->OPEN"
  else
    transition="UNCHANGED"
  fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$number" "$repo" "$tracked" "$state" "$reason" "$closed" "$title" "$transition" >>"$OUT"
  echo "$state $reason $transition" >>"$LOG"
done <"$SNAPSHOT"

if [[ $limited_at -gt 0 ]]; then
  echo "STOPPED: rate limited at row $limited_at of $total" >>"$LOG"
  echo "ERROR: GitHub rate-limited the lookup at row $limited_at of $total; that row and every later one is RATE_LIMITED in $OUT" >&2
  exit 3
fi

echo "DONE" >>"$LOG"
