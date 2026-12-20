#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<EOF
Usage: $PROG [--cap N] [--effort LEVEL] [--log FILE] [--run RUN-FILE]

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

A publish answer publishes the branch's unlanded commits as a PR, in the mode
worktree_review_publish_mode names in the repository's
docs/conventions/source-control.yaml at <base>: held (the default, and the
fallback for an unknown value, which is logged) or ready.
- newest unlanded commit older than 30 days: recorded as release (the rubric
  reserves publish for live work), still subject to the evidence rule;
- worktree_review_publish_owners empty (the default): keep publish-disabled;
- origin is not a GitHub repository under one of those owners: keep
  foreign-owner;
- HEAD already in an open or merged PR in origin's repository (another
  worktree's publish verdict, or GitHub's list of the commit's PRs):
  recorded as release;
- git merge-tree --write-tree <base> <run HEAD> reports a conflict: recorded
  as release, since the work no longer applies and the reap's recovery ref
  keeps the commits; merge-tree failing otherwise: keep merge-check-failed;
- worktree_review_publish_cap (2) pushes already in the last 20 hours:
  no verdict, so the next run judges it again;
- gitleaks git (the plugin's pinned config, worktree allow comments and
  ignore files disregarded) over <base>..<run HEAD> finds a secret, or any
  commit's added lines or message hold a home-directory path: keep scan-hit;
  gitleaks missing or failing: keep scan-unavailable;
- ready, unless the pull-request ready flow's gates are already covered
  (read-pre-ready.sh reads pre_ready, not fail-closed, with verify disabled,
  and code-review and security-review each disabled or reviewed in CI per
  review-venue.sh; any script failure counts as uncovered): publish this
  worktree held instead and log the uncovered gate;
- held: origin has no do-not-merge label: keep label-missing, nothing pushed;
- otherwise lane-push.sh pushes the scanned commit (never a later HEAD);
- ready: gh issue create then files one issue for the change, titled
  "Land recovered work from branch <branch>"; failing: keep issue-failed (pushed, no PR);
- gh pr create opens the PR, titled by the first unlanded commit's subject:
  held, a draft labeled do-not-merge; ready, a ready PR whose body's first
  line closes the issue. The verdict is publish with the PR URL, or keep
  push-failed, or keep pr-failed, which counts toward the publish cap.

A judge answer outside the schema writes no verdict and the run goes on. A
usage or rate-limit error, a timeout or any other judge error stops the run;
the rest stay unjudged until the next run. The run file gains one
{"type":"lane"} line: counts judged, by verdict, published, publish_deferred,
skipped and errors by class, stopped_on, and the store's keep verdicts by
reason.

Options:
  --cap N        Most judge calls this run (default: worktree_review_cap, 25).
  --effort LEVEL Optional effort level passed to the judge (low|medium|high|xhigh|max).
  --log FILE     The reap's log; its directory holds runs/ and verdicts/
                 (default: \${XDG_STATE_HOME:-~/.local/state}/worktree-reap/reap.log).
  --run FILE     Run file to read (default: the newest under runs/).
  -h, --help     Show this help text.

Needs jq; publishing also needs gitleaks and gh. Exit status: 0 finished or
stopped on a usage limit; 1 stopped on another judge error; 2 bad arguments
or a missing dependency.

Environment seams:
  WORKTREE_REVIEW_JUDGE   Judge executable (default: claude).
  WORKTREE_REVIEW_GITLEAKS  gitleaks executable (default: gitleaks).
  WORKTREE_REVIEW_PUSH    Push script (default: lane-push.sh beside this one).
  WORKTREE_REVIEW_PRE_READY  pre_ready reader (default: the pull-request
                          skill's read-pre-ready.sh).
  WORKTREE_REVIEW_VENUE   Review-venue reader (default: the pull-request
                          skill's review-venue.sh).
  GHX_BIN                 gh CLI binary (lib/gh.sh).
  WORKTREE_REAP_SCRIPTS   Override the source-control scripts directory.
  WORKTREE_REAP_NOW       Override current epoch seconds (testing).
EOF
}

cap=""
effort=""
log="${XDG_STATE_HOME:-$HOME/.local/state}/worktree-reap/reap.log"
run_file=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --cap | --effort | --log | --run)
      [[ $# -ge 2 ]] || {
        printf '%s: %s requires a value\n' "$PROG" "$1" >&2
        exit 2
      }
      case "$1" in
        --cap) cap="$2" ;;
        --effort) effort="$2" ;;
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
if [[ -n "$effort" ]]; then
  case "$effort" in
    low | medium | high | xhigh | max) ;;
    *)
      printf '%s: --effort must be one of low, medium, high, xhigh, max (got: %s)\n' "$PROG" "$effort" >&2
      exit 2
      ;;
  esac
fi
resolved_effort="${effort:-${CLAUDE_CODE_EFFORT_LEVEL:-unset}}"
effort_args=()
[[ -n "$effort" ]] && effort_args=(--effort "$effort")
recheck_days="$(resolve_option worktree_review_recheck_days 14)"
publish_cap="$(resolve_option worktree_review_publish_cap 2)"
publish_owners="$(resolve_owner_list worktree_review_publish_owners)"
now="${WORKTREE_REAP_NOW:-$(date +%s)}"
[[ "$now" =~ ^[0-9]+$ ]] || {
  printf '%s: WORKTREE_REAP_NOW must be epoch seconds\n' "$PROG" >&2
  exit 2
}
scripts="${WORKTREE_REAP_SCRIPTS:-$SCRIPT_DIR}"
judge_bin="${WORKTREE_REVIEW_JUDGE:-claude}"
gitleaks_bin="${WORKTREE_REVIEW_GITLEAKS:-gitleaks}"
push_bin="${WORKTREE_REVIEW_PUSH:-$scripts/lane-push.sh}"
pre_ready_bin="${WORKTREE_REVIEW_PRE_READY:-$SCRIPT_DIR/../skills/pull-request/scripts/read-pre-ready.sh}"
venue_bin="${WORKTREE_REVIEW_VENUE:-$SCRIPT_DIR/../skills/pull-request/scripts/review-venue.sh}"
gitleaks_toml="$SCRIPT_DIR/lib/worktree-publish.gitleaks.toml"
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

SCHEMA='{"type":"object","additionalProperties":false,"required":["verdict","keep_reason","why","evidence"],"properties":{"verdict":{"type":"string","enum":["release","keep","publish"]},"keep_reason":{"type":"string","pattern":"^[a-z][a-z0-9-]{0,39}$"},"why":{"type":"string","maxLength":400},"evidence":{"type":"array","maxItems":20,"items":{"type":"string","maxLength":400}}}}'
VALID='type == "object" and (.verdict | IN("release", "keep", "publish"))
  and (.keep_reason | type == "string" and test("^[a-z][a-z0-9-]{0,39}$"))
  and (.why | type == "string") and (.evidence | type == "array" and length <= 20 and all(type == "string"))'

judged=0 released=0 kept=0 published=0 deferred=0 invalid=0 stopped="" lane_rc=0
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
origin_slug() {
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
  [[ "$slug" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]] && printf '%s' "$slug"
}
pr_state() {
  local slug
  slug="$(origin_slug)"
  if [[ -z "$slug" ]]; then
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
  local lines
  mapfile -t -n 100 lines <<<"${held:-none}"
  printf '\n$ held files (untracked or ignored, changed since the worktree was created)\n'
  printf '%s\n' "${lines[@]}"
  mapfile -t -n 50 lines <<<"${inc:-none}"
  printf '\n$ worktree-include.sh diff (carried files)\n'
  printf '%s\n' "${lines[@]}"
  printf '\n$ gh pr list --head %s --state all\n' "$branch"
  pr_state | head -n 60
  printf '</evidence>\n'
}
classify_error() {
  if grep -qiE 'usage limit|rate[ _-]?limit|limit reached|hit your ((weekly|session|daily|monthly) )?limit|too many requests|429' "$@"; then
    printf limit
  elif grep -qiE 'authentication|not authenticated|unauthorized|forbidden|log ?in|credential|api key' "$@"; then
    printf auth
  else
    printf error
  fi
}
unlanded() {
  if [[ -n "$base" ]]; then
    git -C "$path" "$@" "$base..$head"
  else
    git -C "$path" "$@" "$head" --not --remotes
  fi
}
recent_publishes() {
  shopt -s nullglob
  local files=("$state_dir"/verdicts/*.json)
  shopt -u nullglob
  ((${#files[@]})) || {
    printf 0
    return
  }
  jq -s --argjson n "$now" '[.[] | select((.verdict == "publish" or .keep_reason == "pr-failed" or .keep_reason == "issue-failed") and .epoch > $n - 72000)] | length' "${files[@]}" 2>/dev/null || printf 0
}
published_pr() {
  local slug url urls=() files
  slug="$(origin_slug)"
  [[ -n "$slug" ]] && gh_present || return 0
  shopt -s nullglob
  files=("$state_dir"/verdicts/*.json)
  shopt -u nullglob
  ((${#files[@]})) && mapfile -t urls < <(jq -rs --arg h "$head" --arg p "$path" --arg u "https://github.com/$slug/pull/" \
    '[.[] | select(.verdict == "publish" and .head == $h and .path != $p) | .pr // empty | select(startswith($u))] | unique[]' \
    "${files[@]}" 2>/dev/null)
  for url in ${urls[@]+"${urls[@]}"}; do
    if gh pr view "$url" -R "$slug" --json state,commits 2>/dev/null |
      jq -e --arg h "$head" '(.state == "OPEN" or .state == "MERGED") and any(.commits[]; .oid == $h)' >/dev/null 2>&1; then
      printf '%s' "$url"
      return 0
    fi
  done
  gh api "repos/$slug/commits/$head/pulls" 2>/dev/null |
    jq -r --arg u "https://github.com/$slug/pull/" \
      '[.[] | select(.state == "open" or .merged_at != null) | .html_url | select(startswith($u))][0] // empty' 2>/dev/null
}
machine_data_hit() {
  grep -qE '/(home|Users)/[A-Za-z0-9._-]+/|[A-Za-z]:\\Users\\[^\\]+' < <(
    unlanded log --format=%B
    unlanded log -p --format= | grep '^+' | grep -v '^+++ '
  ) 2>/dev/null
}
pin_head() {
  local objects
  objects="$(git -C "$path" rev-parse --path-format=absolute --git-common-dir)/objects" &&
    git init -q "$jdir/pin" && printf '%s\n' "$objects" >"$jdir/pin/.git/objects/info/alternates" &&
    git -C "$jdir/pin" update-ref --no-deref HEAD "$head"
}
has_hold_label() {
  local names
  names="$(gh label list -R "$slug" --search do-not-merge --limit 100 --json name --jq '.[].name' 2>/dev/null)" &&
    grep -qx do-not-merge <<<"$names"
}
scan() {
  local rc=0
  if [[ -z "$base" ]] || ! command -v "$gitleaks_bin" >/dev/null 2>&1; then
    printf unavailable
    return
  fi
  mkdir -p "$jdir/no-ignore"
  (cd "$jdir/cwd" && run_with_timeout 600 "$gitleaks_bin" git --config "$gitleaks_toml" --ignore-gitleaks-allow \
    --gitleaks-ignore-path "$jdir/no-ignore" --exit-code 1 --redact --no-banner \
    --report-format json --report-path "$jdir/gitleaks.json" "--log-opts=$base..$head" "$path" >"$jdir/gitleaks.out" 2>&1) || rc=$?
  if ((rc == 1)) && jq -e 'type == "array" and length > 0' "$jdir/gitleaks.json" >/dev/null 2>&1; then
    printf hit
  elif ((rc != 0)); then
    printf unavailable
  elif machine_data_hit; then
    printf hit
  else
    printf clean
  fi
}
commit_list() { unlanded log --reverse --format='- %h %s' | head -n 50; }
write_issue_body() {
  printf '## Context\n\n'
  printf 'The nightly worktree review lane found commits on %s that no remote held and judged them a distinct change that still merges cleanly into the base branch.\n\n' "\`$branch\`"
  printf '## Proposed work\n\n'
  printf 'Land these commits through the pull request that closes this issue:\n\n'
  commit_list
  printf '\n## Acceptance criteria\n\n'
  printf '%s\n' '- [ ] The commits land on the base branch, adjusted as review requires, or the pull request closes as superseded.'
}
write_body() {
  if [[ "$mode" == ready ]]; then
    printf 'Closes #%s\n\n## Summary\n\n' "$issue"
  else
    printf 'No related issue: recovered unlanded work\n\n## Summary\n\n'
  fi
  printf 'The nightly worktree review lane found commits on %s that no remote held, in the worktree %s, and judged them a distinct change.\n\n' \
    "\`$branch\`" "\`${path/#"$HOME"/\~}\`"
  if [[ "$mode" == ready ]]; then
    printf '## Fix\n\n'
    printf '%s\n\n' "The commits below, unchanged from the worktree; the repository's review and merge lanes finish them."
    printf '## Verification\n\n'
    printf '%s\n\n' "The lane's secret and machine-data scan passed, and the branch merges cleanly into the base branch. The repository's checks run on this pull request."
    printf '## Related\n\n'
    printf 'Recovered from the unpushed branch %s.\n\n' "\`$branch\`"
  else
    printf '## Why a held draft\n\n'
    printf '%s\n\n' "The lane releases abandoned work (already on the base branch, superseded, duplicated, scratch, or no commit in 30 days) to the reap, which keeps a recovery ref of its commits; it publishes only a distinct unlanded change with a commit in the last 30 days. The \`do-not-merge\` label holds this draft until someone takes it over."
  fi
  printf '## Commits\n\n'
  commit_list
}
publish_mode() {
  local v
  v="$(lane_conventions_scalar "$repo" "$base" "$SCRIPT_DIR/../lib/yaml-subset.awk" worktree_review_publish_mode)"
  case "$v" in
    ready) printf ready ;;
    "" | held) printf held ;;
    *)
      printf '  unknown worktree_review_publish_mode %s for %s; using held\n' "$v" "$path" >&2
      printf held
      ;;
  esac
}
ready_uncovered() {
  local pre venue="" step
  if ! pre="$(bash "$pre_ready_bin" --repo "$slug" --base "$1" 2>/dev/null)"; then
    printf 'pre_ready (read-pre-ready.sh failed)'
    return
  fi
  step_state() { awk -v s="$1" '$1 == s { print $2; exit }' <<<"$pre"; }
  case "$(step_state source)" in
    "" | fail-closed)
      printf 'pre_ready (read fail-closed)'
      return
      ;;
    *) ;;
  esac
  if [[ "$(step_state verify)" != disabled ]]; then
    printf verify
    return
  fi
  for step in code-review security-review; do
    [[ "$(step_state "$step")" != disabled ]] || continue
    if [[ -z "$venue" ]] && ! venue="$(bash "$venue_bin" --repo "$slug" 2>/dev/null)"; then
      printf '%s (review-venue.sh failed)' "$step"
      return
    fi
    grep -q "^$step ci " <<<"$venue" || {
      printf '%s (no healthy CI review lane)' "$step"
      return
    }
  done
}
merge_check() {
  local rc=0
  [[ -n "$base" ]] || return 0
  git -C "$path" merge-tree --write-tree "$base" "$head" >"$jdir/merge.out" 2>&1 || rc=$?
  if ((rc == 1)); then
    verdict=release keep_reason=""
    why="the branch no longer merges cleanly into $base: $(grep -m 3 '^CONFLICT' "$jdir/merge.out" | tr '\n' ' ' | head -c 200)recorded as release. $why"
    return 1
  elif ((rc != 0)); then
    keep_reason=merge-check-failed
    why="git merge-tree failed: $(head -c 200 "$jdir/merge.out" | tr '\n' ' ')"
    return 1
  fi
}
publish() {
  local newest slug owner login out base_branch title issue="" mode uncovered draft_args=()
  newest="$(unlanded log -1 --format=%ct)"
  if [[ ! "$newest" =~ ^[0-9]+$ ]] || ((now - newest > LANE_RELEASE_DAYS * 86400)); then
    verdict=release keep_reason=""
    why="publish needs a commit in the last $LANE_RELEASE_DAYS days; recorded as release. $why"
    return 0
  fi
  verdict=keep
  if [[ -z "$publish_owners" ]]; then
    keep_reason=publish-disabled
    return 0
  fi
  slug="$(origin_slug)"
  owner="${slug%%/*}"
  if [[ -z "$slug" || " $publish_owners " != *" ${owner,,} "* ]]; then
    keep_reason=foreign-owner
    return 0
  fi
  pr_url="$(published_pr)"
  if [[ -n "$pr_url" ]]; then
    verdict=release keep_reason=""
    why="commit $head is already in open or merged pull request $pr_url; recorded as release. $why"
    return 0
  fi
  merge_check || return 0
  if (($(recent_publishes) >= publish_cap)); then
    deferred=$((deferred + 1))
    printf '  publish cap %s reached; %s stays unjudged\n' "$publish_cap" "$path"
    return 1
  fi
  case "$(scan)" in
    clean) ;;
    hit)
      keep_reason=scan-hit
      why="publish scan found a secret or machine path; nothing pushed"
      return 0
      ;;
    *)
      keep_reason=scan-unavailable
      why="gitleaks missing or failed: $(head -c 200 "$jdir/gitleaks.out" 2>/dev/null | tr '\n' ' ')"
      return 0
      ;;
  esac
  mode="$(publish_mode)"
  base_branch="$(git -C "$repo" rev-parse --abbrev-ref "$base")"
  base_branch="${base_branch#origin/}"
  if [[ "$mode" == ready ]]; then
    uncovered="$(ready_uncovered "$base_branch")"
    if [[ -n "$uncovered" ]]; then
      printf '  ready-flow gate %s is not covered in %s; publishing %s held\n' "$uncovered" "$slug" "$path"
      mode=held
    fi
  fi
  title="$(unlanded log --reverse --format=%s | head -n 1)"
  if [[ "$mode" == held ]]; then
    if ! gh_present || ! has_hold_label; then
      keep_reason=label-missing
      why="$slug has no do-not-merge label to hold the draft; nothing pushed"
      return 0
    fi
    draft_args=(--draft --label do-not-merge)
  fi
  if ! login="$(gh api user --jq .login 2>"$jdir/gh.err")" || ! pin_head >"$jdir/push.out" 2>&1 ||
    ! bash "$push_bin" --login "$login" --repo "$slug" --branch "$branch" --dir "$jdir/pin" >>"$jdir/push.out" 2>&1; then
    keep_reason=push-failed
    why="push failed: $(cat "$jdir/gh.err" "$jdir/push.out" 2>/dev/null | head -c 200 | tr '\n' ' ')"
    return 0
  fi
  if [[ "$mode" == ready ]]; then
    write_issue_body >"$jdir/issue-body"
    out="$(cd "$jdir/cwd" && gh issue create -R "$slug" --title "Land recovered work from branch $branch" --body-file "$jdir/issue-body" 2>&1)"
    issue="$(printf '%s\n' "$out" | grep -oE 'https://github\.com/[^ ]+/issues/[0-9]+' | tail -n 1)"
    issue="${issue##*/}"
    if [[ -z "$issue" ]]; then
      keep_reason="issue-failed"
      why="pushed; gh issue create failed: $(head -c 200 <<<"$out" | tr '\n' ' ')"
      return 0
    fi
  fi
  write_body >"$jdir/body"
  out="$(cd "$jdir/cwd" && gh pr create -R "$slug" ${draft_args[@]+"${draft_args[@]}"} \
    --base "$base_branch" --head "$branch" \
    --title "$title" --body-file "$jdir/body" 2>&1)"
  pr_url="$(printf '%s\n' "$out" | grep -oE 'https://github\.com/[^ ]+/pull/[0-9]+' | tail -n 1)"
  if [[ -z "$pr_url" ]]; then
    keep_reason=pr-failed
    why="pushed; gh pr create failed: $(head -c 200 <<<"$out" | tr '\n' ' ')"
    if [[ -n "$issue" ]]; then
      if gh issue close "$issue" -R "$slug" --reason "not planned" \
        --comment "The review lane could not open the pull request for this recovered work; it retries on a later run." >/dev/null 2>&1; then
        why+=" (issue #$issue closed)"
      else
        why+=" (issue #$issue left open)"
      fi
    fi
    return 0
  fi
  verdict=publish keep_reason=""
  if [[ "$mode" == ready ]]; then
    why="published as a ready PR closing #$issue: $pr_url"
  else
    why="published as a held draft: $pr_url"
  fi
  published=$((published + 1))
}

lane_verdict_expire "$state_dir" "$now" "$recheck_days"
cli_version="$(run_with_timeout 10 "$judge_bin" --version </dev/null 2>/dev/null | head -n 1 | tr -d '\r')" || cli_version=""
[[ -n "$cli_version" && "$cli_version" != '{'* ]] || cli_version="unknown"
last_model="opus"
run_name="${run_file##*/}"
printf '%s review lane: run %s, cap %s, recheck %s d\n' "$(date -Is)" "$run_name" "$cap" "$recheck_days"
work="$(mktemp -d)"
trap 'rm -rf -- "$work"; { flock -u 8; } 2>/dev/null' EXIT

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
  (cd "$jdir/cwd" && run_with_timeout 600 "$judge_bin" -p --model opus ${effort_args[@]+"${effort_args[@]}"} --restricted --tools Read,Grep,Glob --add-dir "$path" \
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
    printf '  judge error %s on %s (exit %s): %s\n' "$cls" "$path" "$jrc" \
      "$({
        head -c 300 "$jdir/err"
        jq -r '.result // empty' "$jdir/out" 2>/dev/null | head -c 300
      } | tr '\n' ' ')"
    break
  fi
  answer="$(jq -c '.structured_output // empty' "$jdir/out" 2>/dev/null)"
  judge_model="$(jq -r '(.modelUsage // {} | keys | sort | .[0]) // "opus"' "$jdir/out" 2>/dev/null)" || judge_model="opus"
  [[ -n "$judge_model" ]] || judge_model="opus"
  last_model="$judge_model"
  if [[ -z "$answer" ]] || ! jq -e "$VALID" <<<"$answer" >/dev/null 2>&1; then
    invalid=$((invalid + 1))
    printf '  judge answer outside the schema for %s; no verdict written\n' "$path"
    continue
  fi
  verdict="$(jq -r .verdict <<<"$answer")"
  keep_reason="$(jq -r .keep_reason <<<"$answer")"
  why="$(jq -r '.why[0:400]' <<<"$answer")"
  pr_url=""
  if [[ "$verdict" == publish ]] && ! publish; then
    continue
  fi
  if [[ "$verdict" == release ]]; then
    keep_reason=""
    jq -e '.evidence | length > 0' <<<"$answer" >/dev/null || verdict=keep keep_reason=uncited
  fi
  if ! lane_verdict_put "$vfile" "$LANE_KEY" "$verdict" "$now" "$path" "$head" "$reason" "$keep_reason" \
    "${why:0:400}" "$(jq -c '[.evidence[] | .[0:400]]' <<<"$answer")" "$run_name" "$pr_url" \
    "$judge_model" "$resolved_effort" "$cli_version"; then
    ERRORS[write]=$((${ERRORS[write]:-0} + 1))
    stopped="write"
    lane_rc=1
    printf '  could not write the verdict file %s\n' "$vfile"
    break
  fi
  case "$verdict" in
    release) released=$((released + 1)) ;;
    keep) kept=$((kept + 1)) ;;
    *) ;;
  esac
  printf '  judged %-7s %s%s%s\n' "$verdict" "$path" "${keep_reason:+ ($keep_reason)}" "${pr_url:+ $pr_url}"
done

keeps="$(
  shopt -s nullglob
  files=("$state_dir"/verdicts/*.json)
  if ((${#files[@]})); then
    jq -cs '[.[] | select(.verdict == "keep")] | group_by(.keep_reason) | map({(.[0].keep_reason): length}) | add // {}' "${files[@]}" 2>/dev/null
  fi
)"
json_str "$last_model"
model_json="$REPLY"
json_str "$resolved_effort"
effort_json="$REPLY"
json_str "$cli_version"
cli_version_json="$REPLY"
printf '{"type":"lane","end":"%s","model":%s,"effort":%s,"cli_version":%s,"judged":%d,"release":%d,"keep":%d,"published":%d,"publish_deferred":%d,"schema_invalid":%d,"skipped":%s,"errors":%s,"stopped_on":"%s","keeps":%s}\n' \
  "$(date -Is)" "$model_json" "$effort_json" "$cli_version_json" "$judged" "$released" "$kept" "$published" "$deferred" "$invalid" "$(counts_json SKIPPED)" "$(counts_json ERRORS)" "$stopped" "${keeps:-null}" >>"$run_file"
printf '%s review lane: judged %d (release %d, keep %d, published %d, publish deferred %d, outside the schema %d)%s\n' \
  "$(date -Is)" "$judged" "$released" "$kept" "$published" "$deferred" "$invalid" "${stopped:+; stopped on $stopped}"
exit "$lane_rc"
