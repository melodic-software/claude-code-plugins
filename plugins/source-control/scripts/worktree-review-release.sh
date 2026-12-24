#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OWNER_SETTLED="needs-owner uncited"

usage() {
  cat <<EOF
Usage: $PROG <path> --why TEXT [--log FILE]

Records the owner's decision to release a worktree the review lane kept. It
reads the lane verdict for <path> (verdicts/<sha256 of path>.json beside the
log) and rewrites it as release with the same key, dated now, with TEXT as its
why and appended to its evidence. It refuses, changing nothing, unless the
verdict is a keep whose reason is owner-settled ($OWNER_SETTLED) on a
stranded or carried-edited row, and its key still matches the worktree (HEAD,
review reason, index, git diff HEAD, held files, carried files), recomputed as
worktree-review-lane.sh does. It removes nothing: the next nightly reap
removes the worktree as "remove released" after writing its recovery ref.

Options:
  --why TEXT     The owner's decision, recorded in the verdict (required).
  --log FILE     The reap's log; its directory holds verdicts/
                 (default: \${XDG_STATE_HOME:-~/.local/state}/worktree-reap/reap.log).
  -h, --help     Show this help text.

Needs jq, and flock or perl. Exit status: 0 released; 1 refused; 2 bad
arguments or a missing dependency.

Environment seams:
  WORKTREE_REAP_SCRIPTS   Override the source-control scripts directory.
  WORKTREE_REAP_NOW       Override current epoch seconds (testing).
EOF
}

refuse() {
  printf '%s: refusing: %s; nothing changed\n' "$PROG" "$1" >&2
  exit 1
}

path="" why=""
log="${XDG_STATE_HOME:-$HOME/.local/state}/worktree-reap/reap.log"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --why | --log)
      [[ $# -ge 2 ]] || {
        printf '%s: %s requires a value\n' "$PROG" "$1" >&2
        exit 2
      }
      if [[ "$1" == --why ]]; then why="$2"; else log="$2"; fi
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      printf '%s: unknown argument: %s\n' "$PROG" "$1" >&2
      usage >&2
      exit 2
      ;;
    *)
      [[ -z "$path" ]] || {
        printf '%s: one path only\n' "$PROG" >&2
        exit 2
      }
      path="$1"
      shift
      ;;
  esac
done
[[ -n "$path" ]] || {
  printf "%s: a worktree path is required\n" "$PROG" >&2
  exit 2
}
[[ -n "${why//[[:space:]]/}" ]] || {
  printf "%s: --why must give the owner's decision\n" "$PROG" >&2
  exit 2
}

# shellcheck source=lib/worktree-plugin.sh
. "$SCRIPT_DIR/lib/worktree-plugin.sh" 2>/dev/null || {
  printf '%s: lib/worktree-plugin.sh not found under %s; refusing\n' "$PROG" "$SCRIPT_DIR" >&2
  exit 2
}
# shellcheck source=lib/worktree-verdicts.sh
. "$SCRIPT_DIR/lib/worktree-verdicts.sh" 2>/dev/null || {
  printf '%s: lib/worktree-verdicts.sh not found under %s; refusing\n' "$PROG" "$SCRIPT_DIR" >&2
  exit 2
}
# shellcheck source=lib/worktree-facts.sh
. "$SCRIPT_DIR/lib/worktree-facts.sh" 2>/dev/null || {
  printf '%s: lib/worktree-facts.sh not found under %s; refusing\n' "$PROG" "$SCRIPT_DIR" >&2
  exit 2
}
command -v jq >/dev/null 2>&1 || {
  printf '%s: needs jq to read the verdict; nothing changed\n' "$PROG" >&2
  exit 2
}
command -v flock >/dev/null 2>&1 || command -v perl >/dev/null 2>&1 || {
  printf '%s: needs flock or perl to hold its lock; nothing changed\n' "$PROG" >&2
  exit 2
}
now="${WORKTREE_REAP_NOW:-$(date +%s)}"
[[ "$now" =~ ^[0-9]+$ ]] || {
  printf '%s: WORKTREE_REAP_NOW must be epoch seconds\n' "$PROG" >&2
  exit 2
}
scripts="${WORKTREE_REAP_SCRIPTS:-$SCRIPT_DIR}"
state_dir="$(dirname -- "$log")"

[[ "$path" == / ]] || path="${path%/}"
[[ -d "$path" ]] || refuse "no worktree at $path"
vfile="$(lane_verdict_file "$state_dir" "$path")"
if [[ ! -f "$vfile" ]] && real="$(cd -- "$path" && pwd -P)"; then
  path="$real"
  vfile="$(lane_verdict_file "$state_dir" "$path")"
fi
[[ -f "$vfile" ]] || refuse "no review verdict for $path"

exec 8>"$state_dir/lane.lock"
worktree_flock 8 || refuse "the review lane is running (it holds $state_dir/lane.lock); try again after it finishes"

lane_verdict_get "$vfile" "$now" 1
[[ -n "$LANE_V_HASH" ]] || refuse "the verdict file $vfile is unreadable"
IFS=$'\x1f' read -r reason keep_reason run pr < <(jq -r '[.reason, .keep_reason, .run // "", .pr // ""] | map(tostring) | join("\u001f")' "$vfile" 2>/dev/null) ||
  refuse "the verdict file $vfile is unreadable"
case "$reason" in
  stranded | carried-edited) ;;
  *) refuse "$path is a $reason row, which the reap never releases" ;;
esac
[[ "$LANE_V_VERDICT" == keep ]] || refuse "$path has verdict $LANE_V_VERDICT, not keep"
[[ " $OWNER_SETTLED " == *" $keep_reason "* ]] ||
  refuse "$path is kept as $keep_reason, which is not owner-settled ($OWNER_SETTLED)"

repo="$(git -C "$path" worktree list --porcelain 2>/dev/null | sed -n '1s/^worktree //p')"
[[ -n "$repo" ]] || refuse "$path is not a git worktree"
lane_current_key "$scripts" "$repo" "$path" "$reason" "$SCRIPT_DIR/lib/yaml-subset.awk"
case $? in
  0) ;;
  2) refuse "the held-file check for $path failed (exit $held_rc)" ;;
  *) refuse "could not compute the key for $path" ;;
esac
[[ "$LANE_KEY" == "$LANE_V_HASH" ]] ||
  refuse "the verdict no longer matches $path (its HEAD, index, diff, held or carried files changed); the lane judges it again"

head="$(git -C "$path" rev-parse -q --verify HEAD)"
evidence="$(jq -c --arg e "owner release: $why" '[(.evidence // [])[], $e | .[0:400]] | .[-20:]' "$vfile")" ||
  refuse "the verdict file $vfile is unreadable"
lane_verdict_put "$vfile" "$LANE_V_HASH" release "$now" "$path" "$head" "$reason" "" "${why:0:400}" "$evidence" "$run" "$pr" ||
  refuse "could not write $vfile"
printf '%s: released %s; the next reap removes it after writing its recovery ref\n' "$PROG" "$path"
