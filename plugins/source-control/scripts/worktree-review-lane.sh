#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<EOF
Usage: $PROG [--cap N] [--log FILE] [--run RUN-FILE]

Judges the nightly reap's stranded and carried-edited review rows that have no
current lane verdict, oldest last commit first, at most N per run (default:
worktree_review_cap, 25). It skips a row whose worktree is gone, whose HEAD
moved since the run, that has uncommitted changes or an operation in progress,
or whose lock worktree-claim.sh does not prove stale. For each row it collects
the git evidence, asks a read-only judge (claude -p from a directory outside
the worktree, Read, Grep and Glob only, dontAsk, no session saved, 10-minute
timeout) for a JSON verdict, and writes it to verdicts/<sha256 of path>.json
beside the log. A verdict holds the row's key: HEAD, review reason, index,
git diff HEAD, held files with size and ctime, carried-file diff and
contents. A changed key, a keep older than worktree_review_recheck_days (14)
or a release older than 30 days is judged again. The reap removes a row only
on a release whose key still matches; this script removes nothing.

A judge answer outside the schema writes no verdict and the run goes on. A
usage or rate-limit error, a timeout or any other judge error stops the run;
the rest stay unjudged until the next run. The run file gains one
{"type":"lane"} line: counts judged, by verdict, skipped and errors by class,
stopped_on, and the store's keep verdicts by reason.

Options:
  --cap N        Most judge calls this run (default: worktree_review_cap, 25).
  --log FILE     The reap's log; its directory holds runs/ and verdicts/
                 (default: \${XDG_STATE_HOME:-~/.local/state}/worktree-reap/reap.log).
  --run FILE     Run file to read (default: the newest under runs/).
  -h, --help     Show this help text.

Needs jq. Exit status: 0 finished or stopped on a usage limit; 1 stopped on
another judge error; 2 bad arguments or a missing dependency.

Environment seams:
  WORKTREE_REVIEW_JUDGE   Judge executable (default: claude).
  WORKTREE_REAP_SCRIPTS   Override the source-control scripts directory.
  WORKTREE_REAP_NOW       Override current epoch seconds (testing).
EOF
}

cap=""
log="${XDG_STATE_HOME:-$HOME/.local/state}/worktree-reap/reap.log"
run_file=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --cap | --log | --run)
      [[ $# -ge 2 ]] || {
        printf '%s: %s requires a value\n' "$PROG" "$1" >&2
        exit 2
      }
      case "$1" in
        --cap) cap="$2" ;;
        --log) log="$2" ;;
        *) run_file="$2" ;;
      esac
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf '%s: unknown argument: %s\n' "$PROG" "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

# shellcheck source=lib/worktree-verdicts.sh
. "$SCRIPT_DIR/lib/worktree-verdicts.sh" 2>/dev/null || {
  printf '%s: lib/worktree-verdicts.sh not found under %s; refusing\n' "$PROG" "$SCRIPT_DIR" >&2
  exit 2
}
# shellcheck source=../lib/gh.sh
. "$SCRIPT_DIR/../lib/gh.sh" 2>/dev/null || {
  printf '%s: lib/gh.sh not found beside %s; refusing\n' "$PROG" "$SCRIPT_DIR" >&2
  exit 2
}
command -v jq >/dev/null 2>&1 || {
  printf '%s: needs jq to read the run file and the judge answer; nothing judged\n' "$PROG" >&2
  exit 2
}
[[ -n "$cap" ]] || cap="$(resolve_option worktree_review_cap 25)"
[[ "$cap" =~ ^[1-9][0-9]*$ ]] || {
  printf '%s: --cap must be a positive integer\n' "$PROG" >&2
  exit 2
}
recheck_days="$(resolve_option worktree_review_recheck_days 14)"
now="${WORKTREE_REAP_NOW:-$(date +%s)}"
[[ "$now" =~ ^[0-9]+$ ]] || {
  printf '%s: WORKTREE_REAP_NOW must be epoch seconds\n' "$PROG" >&2
  exit 2
}
scripts="${WORKTREE_REAP_SCRIPTS:-$SCRIPT_DIR}"
judge_bin="${WORKTREE_REVIEW_JUDGE:-claude}"
rubric="$(awk '/^## Lane verdicts$/ { f = 1 } f' "$SCRIPT_DIR/../skills/worktree/context/review.md" 2>/dev/null)"
[[ -n "$rubric" ]] || {
  printf '%s: no "## Lane verdicts" rubric in skills/worktree/context/review.md; refusing\n' "$PROG" >&2
  exit 2
}

state_dir="$(dirname -- "$log")"
if [[ -z "$run_file" ]]; then
  run_file="$(find "$state_dir/runs" -maxdepth 1 -type f -name '*.jsonl' 2>/dev/null | sort | tail -n 1)"
fi
if [[ -z "$run_file" || ! -f "$run_file" ]]; then
  printf '%s: no reap run file under %s; nothing to judge\n' "$PROG" "$state_dir/runs"
  exit 0
fi
if command -v flock >/dev/null 2>&1; then
  exec 8>"$state_dir/lane.lock"
  flock -n 8 || {
    printf '%s: another lane run holds %s; exiting\n' "$PROG" "$state_dir/lane.lock"
    exit 0
  }
fi

timeout_bin=""
for t in timeout gtimeout; do
  command -v "$t" >/dev/null 2>&1 && {
    timeout_bin="$t"
    break
  }
done
run_with_timeout() {
  local secs="$1" pid dog rc
  shift
  if [[ -n "$timeout_bin" ]]; then
    "$timeout_bin" "$secs" "$@"
    return
  fi
  "$@" &
  pid=$!
  (
    sleep "$secs"
    kill -TERM "$pid"
  ) >/dev/null 2>&1 &
  dog=$!
  wait "$pid"
  rc=$?
  kill "$dog" 2>/dev/null
  wait "$dog" 2>/dev/null
  ((rc == 143)) && rc=124
  return "$rc"
}

SCHEMA='{"type":"object","additionalProperties":false,"required":["verdict","keep_reason","why","evidence"],"properties":{"verdict":{"type":"string","enum":["release","keep"]},"keep_reason":{"type":"string","pattern":"^[a-z][a-z0-9-]{0,39}$"},"why":{"type":"string","maxLength":400},"evidence":{"type":"array","maxItems":20,"items":{"type":"string","maxLength":400}}}}'
VALID='type == "object" and (.verdict | IN("release", "keep", "publish"))
  and (.keep_reason | type == "string" and test("^[a-z][a-z0-9-]{0,39}$"))
  and (.why | type == "string") and (.evidence | type == "array" and length <= 20 and all(type == "string"))'

judged=0 released=0 kept=0 invalid=0 stopped="" lane_rc=0
declare -A SKIPPED=() ERRORS=()
skip() {
  SKIPPED[$1]=$((${SKIPPED[$1]:-0} + 1))
  printf '  skip %-16s %s\n' "$1" "$path"
}
counts_json() {
  local -n m="$1"
  local k out=""
  for k in "${!m[@]}"; do out+="${out:+,}\"$k\":${m[$k]}"; done
  printf '{%s}' "$out"
}
ev() {
  printf '\n$ %s\n' "$1"
  shift
  "$@" 2>&1 | head -n 100
}
in_progress() {
  local f
  for f in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG rebase-merge rebase-apply; do
    [[ -e "$gd/$f" ]] && return 0
  done
  return 1
}
pr_state() {
  local url slug
  url="$(git -C "$repo" remote get-url origin 2>/dev/null)" || url=""
  case "$url" in
    https://github.com/*) slug="${url#https://github.com/}" ;;
    git@github.com:*) slug="${url#git@github.com:}" ;;
    ssh://git@github.com/*) slug="${url#ssh://git@github.com/}" ;;
    *) slug="" ;;
  esac
  slug="${slug%/}"
  slug="${slug%.git}"
  if [[ ! "$slug" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
    printf 'unavailable: origin is not a GitHub repository\n'
  elif ! gh_present; then
    printf 'unavailable: gh is not installed\n'
  else
    run_with_timeout 60 gh pr list -R "$slug" --head "$branch" --state all --limit 10 \
      --json number,state,url,headRefOid,isCrossRepository,mergedAt,closedAt 2>&1 || printf 'unavailable: gh pr list failed\n'
  fi
}
write_prompt() {
  printf 'You judge one git worktree for the nightly worktree reap review lane. Read the rubric, the evidence and, where it helps, the worktree files (read-only), then answer with the JSON the schema asks for.\n\n%s\n\n' "$rubric"
  printf 'Worktree: %s\nBranch: %s\nHEAD: %s\nReview reason: %s\nBase: %s\nNow (UTC): %s\n\n<evidence>' \
    "$path" "$branch" "$head" "$reason" "${base:-none}" "$(TZ=UTC0 printf '%(%Y-%m-%dT%H:%M:%SZ)T' "$now")"
  ev "git log --format='%h %cI %s' HEAD --not --remotes" git -C "$path" log --format='%h %cI %s' HEAD --not --remotes
  if [[ -n "$base" ]]; then
    ev "git cherry -v $base HEAD" git -C "$path" cherry -v "$base" HEAD
    ev "git diff --stat $base...HEAD" git -C "$path" diff --stat "$base...HEAD"
  fi
  printf '\n$ held files (untracked or ignored, changed since the worktree was created)\n%s\n' "${held:-none}" | head -n 102
  printf '\n$ worktree-include.sh diff (carried files)\n%s\n' "${inc:-none}" | head -n 52
  printf '\n$ gh pr list --head %s --state all\n' "$branch"
  pr_state | head -n 60
  printf '</evidence>\n'
}
classify_error() {
  if grep -qiE 'usage limit|rate[ _-]?limit|limit reached|hit your limit|too many requests|429' "$@"; then
    printf limit
  elif grep -qiE 'authentication|not authenticated|unauthorized|forbidden|log ?in|credential|api key' "$@"; then
    printf auth
  else
    printf error
  fi
}

lane_verdict_expire "$state_dir" "$now" "$recheck_days"
run_name="${run_file##*/}"
printf '%s review lane: run %s, cap %s, recheck %s d\n' "$(date -Is)" "$run_name" "$cap" "$recheck_days"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"' EXIT

mapfile -t rows < <(
  jq -r 'select(.type == "worktree" and .verdict == "review" and (.reason == "stranded" or .reason == "carried-edited"))
    | [.path, .repo, .branch, .head, .reason] | @tsv' "$run_file" 2>/dev/null | tr -d '\r' |
    while IFS=$'\t' read -r p r b h why; do
      printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$(git -C "$p" log -1 --format=%ct HEAD 2>/dev/null || printf 0)" "$p" "$r" "$b" "$h" "$why"
    done | LC_ALL=C sort -n -k1,1
)

for line in "${rows[@]}"; do
  IFS=$'\t' read -r _ path repo branch head reason <<<"$line"
  [[ -d "$path" ]] || {
    skip missing
    continue
  }
  [[ "$(git -C "$path" rev-parse -q --verify HEAD)" == "$head" ]] || {
    skip head-moved
    continue
  }
  if ! gd="$(git -C "$path" rev-parse --absolute-git-dir 2>/dev/null)" ||
    ! status="$(git -C "$path" status --porcelain 2>/dev/null)" || [[ -n "$status" ]] || in_progress; then
    skip dirty
    continue
  fi
  if [[ -f "$gd/locked" ]] &&
    ! bash "$scripts/worktree-claim.sh" stale "$path" --repo-dir "$repo" >/dev/null 2>&1; then
    skip live-lock
    continue
  fi
  base="$(lane_repo_base "$repo")" || base=""
  lane_regen_args "$repo" "$base" "$SCRIPT_DIR/../lib/yaml-subset.awk"
  held_rc=0
  held="$(bash "$scripts/worktree-held-files.sh" "$path" --main-root "$repo" ${REGEN_ARGS[@]+"${REGEN_ARGS[@]}"} 2>&1)" || held_rc=$?
  ((held_rc == 0)) && held=""
  ((held_rc <= 1)) || {
    skip held-unreadable
    continue
  }
  inc="$(bash "$scripts/worktree-include.sh" diff "$path" --main-root "$repo" --worktree-only 2>/dev/null)"
  lane_verdict_key "$path" "$reason" "$held" "$inc" || {
    skip key-unreadable
    continue
  }
  vfile="$(lane_verdict_file "$state_dir" "$path")"
  if lane_verdict_get "$vfile" "$now" "$recheck_days" && [[ "$LANE_V_HASH" == "$LANE_KEY" ]]; then
    skip verdicted
    continue
  fi
  if ((judged >= cap)); then
    stopped=cap
    break
  fi
  judged=$((judged + 1))
  jdir="$work/$judged"
  mkdir -p "$jdir/cwd"
  write_prompt >"$jdir/prompt"
  jrc=0
  (cd "$jdir/cwd" && run_with_timeout 600 "$judge_bin" -p --model opus --restricted --tools Read,Grep,Glob --add-dir "$path" \
    --setting-sources user --strict-mcp-config --permission-mode dontAsk --no-session-persistence \
    --output-format json --json-schema "$SCHEMA" <"$jdir/prompt" >"$jdir/out" 2>"$jdir/err") || jrc=$?
  cls=""
  if ((jrc == 124)); then
    cls=timeout
  elif ! jq -e 'type == "object"' "$jdir/out" >/dev/null 2>&1; then
    cls="$(classify_error "$jdir/out" "$jdir/err")"
    [[ "$cls" == error ]] && cls=crash
  elif jq -e '.is_error == true' "$jdir/out" >/dev/null 2>&1 || ((jrc != 0)); then
    jq -r '.result // ""' "$jdir/out" >"$jdir/result" 2>/dev/null
    cls="$(classify_error "$jdir/result" "$jdir/err")"
  fi
  if [[ -n "$cls" ]]; then
    ERRORS[$cls]=$((${ERRORS[$cls]:-0} + 1))
    stopped="$cls"
    [[ "$cls" == limit ]] || lane_rc=1
    printf '  judge error %s on %s (exit %s): %s\n' "$cls" "$path" "$jrc" "$(head -c 300 "$jdir/err" | tr '\n' ' ')"
    break
  fi
  answer="$(jq -c '.structured_output // empty' "$jdir/out" 2>/dev/null)"
  if [[ -z "$answer" ]] || ! jq -e "$VALID" <<<"$answer" >/dev/null 2>&1; then
    invalid=$((invalid + 1))
    printf '  judge answer outside the schema for %s; no verdict written\n' "$path"
    continue
  fi
  verdict="$(jq -r .verdict <<<"$answer")"
  keep_reason="$(jq -r .keep_reason <<<"$answer")"
  if [[ "$verdict" == publish ]]; then
    verdict=keep keep_reason=publish-pending
  elif [[ "$verdict" == release ]]; then
    keep_reason=""
    jq -e '.evidence | length > 0' <<<"$answer" >/dev/null || verdict=keep keep_reason=uncited
  fi
  if ! lane_verdict_put "$vfile" "$LANE_KEY" "$verdict" "$now" "$path" "$head" "$reason" "$keep_reason" \
    "$(jq -r '.why[0:400]' <<<"$answer")" "$(jq -c '[.evidence[] | .[0:400]]' <<<"$answer")" "$run_name"; then
    ERRORS[write]=$((${ERRORS[write]:-0} + 1))
    stopped="write"
    lane_rc=1
    printf '  could not write the verdict file %s\n' "$vfile"
    break
  fi
  if [[ "$verdict" == release ]]; then released=$((released + 1)); else kept=$((kept + 1)); fi
  printf '  judged %-7s %s%s\n' "$verdict" "$path" "${keep_reason:+ ($keep_reason)}"
done

keeps="$(
  shopt -s nullglob
  files=("$state_dir"/verdicts/*.json)
  if ((${#files[@]})); then
    jq -cs '[.[] | select(.verdict == "keep")] | group_by(.keep_reason) | map({(.[0].keep_reason): length}) | add // {}' "${files[@]}" 2>/dev/null
  fi
)"
printf '{"type":"lane","end":"%s","judged":%d,"release":%d,"keep":%d,"schema_invalid":%d,"skipped":%s,"errors":%s,"stopped_on":"%s","keeps":%s}\n' \
  "$(date -Is)" "$judged" "$released" "$kept" "$invalid" "$(counts_json SKIPPED)" "$(counts_json ERRORS)" "$stopped" "${keeps:-null}" >>"$run_file"
printf '%s review lane: judged %d (release %d, keep %d, outside the schema %d)%s\n' \
  "$(date -Is)" "$judged" "$released" "$kept" "$invalid" "${stopped:+; stopped on $stopped}"
exit "$lane_rc"
