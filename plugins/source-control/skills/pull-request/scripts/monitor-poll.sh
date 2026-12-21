#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THREADS_SCRIPT="${SCRIPT_DIR%/*/*/*}/scripts/source-control-review-threads"
# shellcheck source=plugins/source-control/lib/gh.sh
source "${SCRIPT_DIR%/*/*/*}/lib/gh.sh"

usage() {
  cat >&2 <<'EOF'
usage: monitor-poll.sh --pr <n>[,<n>...] [--pr <n> ...] (--checkout <dir> | --repo <owner>/<repo>) [--interval <seconds>] [--safety-interval <seconds>] [--no-events] [--baseline <file>] [--snapshot <file>] [--cache-dir <dir>] [--once] [--until-settled] [--verdict] [--include-skipped]

The pull-request monitor's Monitor watch: polls one or more PRs of one repository over REST and
prints a line for each check that finishes (a skipped or neutral one only with --include-skipped;
a fail another in-flight run of its workflow on the head will report again is labeled "(superseded)"),
a NO-CHECK-RUNS line naming any open GitHub Actions or Webhooks incident when the head has no check
run 10 minutes after the watch first saw it, each new comment on the three review surfaces, each
change in the unresolved review-thread count, and each new pr-verify verdict at the PR's head
where the base branch has .github/workflows/pr-verify.yml. Contract: reference/monitor-auto-watch.md 3.0.1
of the pull-request skill; the GitHub facts behind each read:
reference/providers/github/pull-request/monitor.md "Poll checks over REST" in this plugin.

  --pr                the PR to watch; repeat it, or pass a comma-separated list, to watch several
                      PRs in one loop. With several, every line opens with "PR #<n> ", the watch
                      attaches one event stream per PR and polls a PR when its stream wakes, and
                      --snapshot and --baseline name one file per PR, <file>.<n>
  --checkout          the checkout of the PR's repository; target-repo.sh resolves the repository
  --repo              the PR's base repository, named explicitly (a triangular flow); wins over --checkout
  --interval          seconds between polls in fallback mode, default 90. The script's own reads are
                      conditional requests; the three check reads (lib/gh-reads-checks.sh) are conditional
                      when the lib/gh.sh seam runs lib/gh-reads.sh (every call outside CI) on bash 4
                      or later. Then a poll where nothing changed counts nothing against the REST rate limit
  --safety-interval   max seconds between safety polls of every PR while gh event listen is active, default 600
                      (clamped up to --interval if --interval is larger)
  --no-events         disable gh event listen and poll on --interval (same as MONITOR_POLL_EVENTS=0).
                      The watch also polls every PR on --interval when any PR's stream fails to
                      attach, or ends before its PR is merged or closed. It first prints one
                      EVENTS-LIMIT line when gh rejected a stream with its subscription limit error
  --baseline          re-arm only: the file a --snapshot run of this script wrote
  --snapshot          read the checks and the verdicts once, write them to this file under a marker line, then exit
  --cache-dir         keep each of this script's own reads' ETag and body (not the check reads, which
                      lib/gh-reads.sh caches) in a file per repository, PR and endpoint under this
                      directory, so a restarted watch, --snapshot or --verdict run sends conditional
                      requests from its first poll; a PR's files go once the watch sees it merged or
                      closed, and files older than 7 days go at start. Without it the cache lives in memory
  --once              exit 0 at the end of the first poll that printed a check, comment, thread or verdict line
  --until-settled     exit 0 with a SETTLED summary once every watched PR has checks and zero pending across
                      consecutive polls (default 2, MONITOR_POLL_SETTLE_POLLS), or immediately on any failure,
                      cancel, merge conflict, actionable comment, review, thread increase, verdict, outage, or merge/close
  --verdict           read the pr-verify verdicts at the head once, print them, then exit
  --include-skipped   also print a line for each check that finishes skipped or neutral

Exit 0: every watched PR is merged or closed, the snapshots were written, a --once poll printed
        a line, a --until-settled watch settled or saw an urgent event, or a --verdict run read the verdicts.
Exit 1: the repository did not resolve, a snapshot run's checks read failed, or a --verdict
        run's read failed, for any of the PRs.
Exit 2: a rate limit stopped the watch.
Exit 3: usage error.
EOF
  exit 3
}

PRS=()
CHECKOUT=""
OWNER_REPO=""
INTERVAL=90
SAFETY_INTERVAL=600
SAFETY_SET=0
USE_EVENTS=1
[[ "${MONITOR_POLL_EVENTS:-1}" == 0 ]] && USE_EVENTS=0
BASELINE_FILE=""
SNAPSHOT_FILE=""
CACHE_ROOT=""
ONCE=0
UNTIL_SETTLED=0
VERDICT_ONLY=0
CHECK_RE=': (pass|fail|cancel)$'
OUTAGE_AFTER=${MONITOR_POLL_OUTAGE_AFTER:-600}
[[ "$OUTAGE_AFTER" =~ ^[0-9]+$ ]] || OUTAGE_AFTER=600
SETTLE_POLLS=${MONITOR_POLL_SETTLE_POLLS:-2}
[[ "$SETTLE_POLLS" =~ ^[1-9][0-9]*$ ]] || SETTLE_POLLS=2
while [[ $# -gt 0 ]]; do
  case "$1" in
    --once)
      ONCE=1
      shift
      continue
      ;;
    --until-settled)
      UNTIL_SETTLED=1
      shift
      continue
      ;;
    --verdict)
      VERDICT_ONLY=1
      shift
      continue
      ;;
    --no-events)
      USE_EVENTS=0
      shift
      continue
      ;;
    --include-skipped)
      CHECK_RE=': (pass|fail|skipping|cancel)$'
      shift
      continue
      ;;
    *) ;;
  esac
  [[ $# -ge 2 ]] || usage
  case "$1" in
    --pr)
      [[ "$2" != *$'\n'* ]] || usage
      IFS=, read -ra pr_list <<<"$2"
      for pr_n in "${pr_list[@]}"; do
        [[ "$pr_n" =~ ^[0-9]+$ ]] || usage
        [[ " ${PRS[*]} " == *" $pr_n "* ]] || PRS+=("$pr_n")
      done
      ;;
    --checkout) CHECKOUT=$2 ;;
    --repo) OWNER_REPO=$2 ;;
    --interval) INTERVAL=$2 ;;
    --safety-interval)
      SAFETY_INTERVAL=$2
      SAFETY_SET=1
      ;;
    --baseline) BASELINE_FILE=$2 ;;
    --snapshot) SNAPSHOT_FILE=$2 ;;
    --cache-dir) CACHE_ROOT=$2 ;;
    *) usage ;;
  esac
  shift 2
done
npr=${#PRS[@]}
((npr > 0)) || usage
multi=0
((npr > 1)) && multi=1
[[ "$INTERVAL" =~ ^[0-9]+$ ]] || usage
[[ "$SAFETY_INTERVAL" =~ ^[1-9][0-9]*$ ]] || usage
[[ "$SAFETY_SET" -eq 0 && "$INTERVAL" -gt "$SAFETY_INTERVAL" ]] && SAFETY_INTERVAL=$INTERVAL
[[ -n "$OWNER_REPO" || -n "$CHECKOUT" ]] || usage
if [[ -z "$OWNER_REPO" ]]; then
  OWNER_REPO=$(bash "$SCRIPT_DIR/target-repo.sh" --dir "$CHECKOUT") || exit 1
fi
[[ "$OWNER_REPO" == */* ]] || usage
OWNER=${OWNER_REPO%%/*} REPO=${OWNER_REPO#*/}

SHOWN='def shown: if test("[\u0000-\u001f\u007f\\\\]") then tojson else . end; '
SNAPSHOT_MARK='# monitor-poll checks snapshot'
VERDICT_KEY='^PR-VERIFY (pass|pass-notes|fail) [0-9a-f]{40}$'
pr_file() {
  if [[ "$multi" -eq 1 ]]; then
    printf '%s.%s' "$1" "$PR_NUMBER"
  else
    printf '%s' "$1"
  fi
}
load_baseline() {
  local file
  prev_checks="" baselined=0 pv_seen="" pv_based=0
  [[ -n "$BASELINE_FILE" ]] || return 0
  file=$(pr_file "$BASELINE_FILE")
  if [[ "$(head -n 1 "$file" 2>/dev/null | tr -d '\r')" == "$SNAPSHOT_MARK" ]]; then
    prev_checks=$(tail -n +2 "$file" | tr -d '\r' | grep -v '^$' | grep -vE "$VERDICT_KEY" | sort || true)
    pv_seen=$(tail -n +2 "$file" | tr -d '\r' | grep -E "$VERDICT_KEY" || true)
    baselined=1
    pv_based=1
  else
    echo "${pfx}BASELINE-UNREADABLE $file — missing or not a snapshot this script wrote; first checks poll only records; run a full scan"
  fi
}

PR_VARS="prev_checks baselined pv_seen pv_based last_comment_ts prev_threads prev_mergeable_state state head_sha base_ref default_branch base_repo head_ref pv_base pv_on watch_start cache_dir held head_seen head_since outage_done"
pr_load() {
  local v
  PR_NUMBER=${PRS[$1]}
  pfx=""
  [[ "$multi" -eq 1 ]] && pfx="PR #$PR_NUMBER "
  for v in $PR_VARS; do eval "$v=\${pr_${v}[$1]-}"; done
}
pr_save() {
  local v
  for v in $PR_VARS; do eval "pr_${v}[$1]=\$$v"; done
}
pfx=""
watch_start=$(date -u +%Y-%m-%dT%H:%M:%SZ)
proc_start=$watch_start
CACHE_MARK='# monitor-poll etag cache 1'
cache_dir=""
if [[ -n "$CACHE_ROOT" ]] && mkdir -p "$CACHE_ROOT"; then
  find "$CACHE_ROOT" -mindepth 2 -maxdepth 2 -path "$CACHE_ROOT/*+*+*/*" -type f -mmin +10080 -delete 2>/dev/null
  find "$CACHE_ROOT" -mindepth 1 -maxdepth 1 -type d -name '*+*+*' -empty -delete 2>/dev/null
else
  CACHE_ROOT=""
fi
cache_open() {
  local first_watch_start_for_stable_etags=""
  cache_dir="" watch_start=$proc_start
  [[ -n "$CACHE_ROOT" ]] || return 0
  cache_dir="$CACHE_ROOT/${OWNER//[^A-Za-z0-9._-]/_}+${REPO//[^A-Za-z0-9._-]/_}+$PR_NUMBER"
  [[ -f "$cache_dir/since" ]] && first_watch_start_for_stable_etags=$(<"$cache_dir/since")
  if [[ "$first_watch_start_for_stable_etags" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
    watch_start=$first_watch_start_for_stable_etags
  elif mkdir -p "$cache_dir"; then
    printf '%s\n' "$watch_start" >"$cache_dir/since"
  fi
}
poll=0
emitted=0
urgent=0
errs=""
read_into() {
  local all rest
  all=$({
    out=$("$@")
    printf '\037%s:%s' "$?" "$out"
  } 2>&1)
  errs+=${all%%$'\037'*}
  rest=${all#*$'\037'}
  out=${rest#*:}
  return "${rest%%:*}"
}

per_page=100
c_url=() c_etag=() c_body=() c_next=() c_full=()
link_next='<([^>]*)>; rel="next"'
cache_find() {
  local i
  for ((i = 0; i < ${#c_url[@]}; i++)); do
    [[ "${c_url[i]}" == "$1" ]] && ci=$i && return 0
  done
  ci=${#c_url[@]}
  return 1
}
cache_file() {
  local key=${1#"repos/$OWNER/$REPO/"}
  cache_path=$cache_dir/${key//[^A-Za-z0-9._-]/_}
}
cache_load() {
  local mark url tag next full sum body
  [[ -n "$cache_dir" ]] || return 1
  cache_file "$1"
  [[ -f "$cache_path" ]] || return 1
  {
    IFS= read -r mark && IFS= read -r url && IFS= read -r tag && IFS= read -r next &&
      IFS= read -r full && IFS= read -r sum && body=$(cat)
  } <"$cache_path" 2>/dev/null
  if [[ "$mark" == "$CACHE_MARK" && "$url" == "$1" && -n "$tag" && "$full" =~ ^[01]$ &&
    "$sum" == "$(printf '%s' "$body" | cksum)" ]]; then
    c_url[ci]=$1 c_etag[ci]=$tag c_body[ci]=$body c_next[ci]=$next c_full[ci]=$full
    return 0
  fi
  echo "monitor-poll: unreadable ETag cache entry, reading unconditionally: $cache_path" >&2
  return 1
}
cache_save() {
  [[ -n "$cache_dir" ]] || return 0
  cache_file "${c_url[$1]}"
  mkdir -p "$cache_dir" &&
    printf '%s\n%s\n%s\n%s\n%s\n%s\n%s' "$CACHE_MARK" "${c_url[$1]}" "${c_etag[$1]}" "${c_next[$1]}" \
      "${c_full[$1]}" "$(printf '%s' "${c_body[$1]}" | cksum)" "${c_body[$1]}" >"$cache_path.$$.tmp" &&
    mv -f "$cache_path.$$.tmp" "$cache_path"
}
cache_commit() {
  local i
  for ((i = 0; i < ${#s_url[@]}; i++)); do
    cache_find "${s_url[i]}"
    c_url[ci]=${s_url[i]} c_etag[ci]=${s_etag[i]} c_body[ci]=${s_body[i]} c_next[ci]=${s_next[i]} c_full[ci]=${s_full[i]}
    cache_save "$ci"
  done
  s_url=()
}
cget() {
  local url=$1 first=$1 page=1 pages="" head body status tag next line full n
  local -a cond
  fresh=0 s_url=() s_etag=() s_body=() s_next=() s_full=()
  while [[ -n "$url" ]]; do
    cond=()
    { cache_find "$url" || cache_load "$url"; } && cond=(-H "If-None-Match: ${c_etag[ci]}")
    read_into gh api -i "${cond[@]}" "$url"
    out=${out//$'\r'/}
    head=${out%%$'\n\n'*} body=""
    [[ "$head" != "$out" ]] && body=${out#*$'\n\n'}
    status=${head%%$'\n'*} status=${status#* } status=${status%% *}
    cget_status=$status
    tag="" next=""
    while IFS= read -r line; do
      case "$line" in
        [Ee][Tt][Aa][Gg]:*) tag=${line#*: } ;;
        [Ll][Ii][Nn][Kk]:*) [[ "$line" =~ $link_next ]] && next=${BASH_REMATCH[1]} ;;
        *) ;;
      esac
    done <<<"$head"
    if [[ "$status" == 304 ]] && cache_find "$url"; then
      body=${c_body[ci]} next=${c_next[ci]} full=${c_full[ci]}
    elif [[ "$status" == 200 ]]; then
      fresh=1
      n=$(printf '%s' "$body" | jq 'if type == "array" then length else ([.[] | arrays | length] | max // 0) end' 2>/dev/null)
      full=0
      [[ "${n//$'\r'/}" -ge "$per_page" ]] 2>/dev/null && full=1
      if [[ -n "$tag" ]]; then
        n=${#s_url[@]}
        s_url[n]=$url s_etag[n]=$tag s_body[n]=$body s_next[n]=$next s_full[n]=$full
      fi
    else
      return 1
    fi
    pages+=$body$'\n'
    page=$((page + 1))
    [[ -z "$next" && "$full" -eq 1 && "$first" == *per_page=* ]] && next="$first&page=$page"
    url=$next
  done
  out=$pages
  [[ "${2:-}" == defer ]] || cache_commit
}

# Verdict and FAIL-index artifact names (artifactName, failIndexNames):
# https://github.com/melodic-software/claude-code-plugins/blob/main/.github/scripts/pr-verify/write-verdict.mjs
pv_base="" pv_on=0
verdict_read() {
  local v name ref d n before ids_pr
  pv_now=""
  [[ -n "$base_ref" && "$base_ref" != null && "$default_branch" != null && "$base_repo" == */* ]] || return 1
  if [[ "$pv_base" != "$base_ref" ]]; then
    ref=$(jq -rn --arg r "$base_ref" '$r | @uri') || return 1
    before=${#errs}
    if cget "repos/$OWNER/$REPO/contents/.github/workflows/pr-verify.yml?ref=$ref"; then
      pv_on=1
    elif [[ "$cget_status" == 404 || "${errs:before}" == *"(HTTP 404)"* ]]; then
      pv_on=0
    else
      return 1
    fi
    pv_base=$base_ref
  fi
  [[ "$pv_on" -eq 1 ]] || return 0
  d=$(printf '%s' "$head_ref" | { sha256sum 2>/dev/null || shasum -a 256 2>/dev/null; } | cut -c1-16)
  [[ "$d" =~ ^[0-9a-f]{16}$ ]] || d=""
  for v in pass pass-notes; do
    for name in "pr-verify-$PR_NUMBER-$head_sha-$v" ${d:+"pr-verify-$PR_NUMBER-$head_sha-$v-$d"}; do
      pv_runs "$name" || return 1
      if [[ -n "$pv_ids" ]]; then
        pv_now+="PR-VERIFY $v $head_sha"$'\n'
        break
      fi
    done
  done
  pv_runs "pr-verify-index-pr-$PR_NUMBER" || return 1
  ids_pr=$pv_ids
  [[ -n "$ids_pr" ]] || return 0
  pv_runs "pr-verify-index-sha-$head_sha" || return 1
  for n in $pv_ids; do
    [[ " $ids_pr " == *" $n "* ]] && pv_now+="PR-VERIFY fail $head_sha"$'\n' && break
  done
  return 0
}
pv_runs() {
  local id ok ids
  pv_ids=""
  cget "repos/$OWNER/$REPO/actions/artifacts?name=$1&per_page=$per_page" || return 1
  # shellcheck disable=SC2016 # $n and $d are jq variables
  ids=$(printf '%s' "$out" | jq -s -r --arg n "$1" --arg d "$default_branch" \
    '[.[].artifacts[]? | select(.name == $n and .expired == false and .workflow_run.head_branch == $d) | .workflow_run.id] | unique | .[]') || return 1
  for id in ${ids//$'\r'/}; do
    [[ "$id" =~ ^[0-9]+$ ]] || continue
    cget "repos/$OWNER/$REPO/actions/runs/$id" || return 1
    ok=$(printf '%s' "$out" | jq -r --arg def "$default_branch" --arg repo "$base_repo" -f "$SCRIPT_DIR/pr-verify-run.jq") || return 1
    [[ "${ok//$'\r'/}" == true ]] && pv_ids+="$id "
  done
  return 0
}
pv_wanted() {
  [[ "$checks_ok" -eq 1 ]] && { [[ "$pv_based" -eq 0 ]] || ! grep -q ': pending$' <<<"$run_rows"; }
}
pv_print() {
  if [[ "$1" == "PR-VERIFY fail "* ]]; then
    echo "$pfx$1 — label pr-verify-failed; its notes are the review threads that open with <!-- pr-verify:fail-note -->"
  else
    echo "$pfx$1"
  fi
}
emit_lines() {
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    printf '%s%s\n' "$pfx" "$line"
    emitted=1
    urgent=1
  done
}
emit_comment_lines() {
  local flag line
  while IFS=$'\t' read -r flag line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    printf '%s%s\n' "$pfx" "$line"
    emitted=1
    [[ "$flag" == "1" ]] && urgent=1
  done
}
superseder() {
  local kind line wf id suite
  sup_run="" sup_wf=""
  while IFS=$'\t' read -r kind line wf id; do
    [[ "$kind" == run && "$line" == "$1" ]] && sup_wf=$wf && break
  done <<<"$rows"
  [[ -n "$sup_wf" && "$id" =~ ^[0-9]+$ ]] || return 1
  cget "repos/$OWNER/$REPO/check-runs/$id" || return 1
  suite=$(printf '%s' "$out" | jq -r '.check_suite.id // empty') || return 1
  cget "repos/$OWNER/$REPO/actions/runs?head_sha=$head_sha&per_page=$per_page" || return 1
  # shellcheck disable=SC2016 # $wf and $s are jq variables
  sup_run=$(printf '%s' "$out" | jq -s -r --arg wf "$sup_wf" --arg s "${suite//$'\r'/}" "$SHOWN"'
    [.[].workflow_runs[]? | select((.name // "" | shown) == $wf and .status != "completed"
      and (.check_suite_id | tostring) != $s) | .id] | first // empty') || return 1
  sup_run=${sup_run//$'\r'/}
  [[ "$sup_run" =~ ^[0-9]+$ ]]
}
emit_checks() {
  local line held_now=""
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    if [[ "$line" == *": fail" ]] && superseder "$line"; then
      held_now+="$line"$'\t'"$sup_run"$'\n'
      grep -qxF -- "$line"$'\t'"$sup_run" <<<"$held" && continue
      line="$line (superseded). $sup_wf run $sup_run on this head is still in progress; its own result for this check follows"
    elif [[ "$line" == *": fail" || "$line" == *": cancel" ]]; then
      urgent=1
    fi
    printf '%s%s\n' "$pfx" "$line"
    emitted=1
  done
  held=$held_now
}
outage_check() {
  local status_json found mins
  if [[ "$head_seen" != "$head_sha" ]]; then
    head_seen=$head_sha head_since=$SECONDS
  fi
  [[ -z "$run_rows" && "$outage_done" != "$head_sha" ]] || return 0
  ((SECONDS - head_since >= OUTAGE_AFTER)) || return 0
  outage_done=$head_sha
  mins=$(((SECONDS - head_since) / 60))
  if status_json=$(curl -fsS --max-time 10 https://www.githubstatus.com/api/v2/incidents/unresolved.json 2>&1) &&
    found=$(printf '%s' "$status_json" | jq -r 'def clean: tostring | gsub("[\u0000-\u001f\u007f]"; " ");
      [.incidents[]? | select(any(.components[]?; .name | test("^(actions|webhooks)$"; "i"))
        or (.name // "" | test("actions|webhooks"; "i")))
       | "\(.id | clean) \"\(.name | clean)\" (\(.status | clean)) \(.shortlink // "" | clean)"] | join("; ")'); then
    found=${found//$'\r'/}
    found=${found:+GitHub incident open: $found}
  else
    found="githubstatus.com unread: $(grep -m1 . <<<"$status_json")"
  fi
  echo "${pfx}NO-CHECK-RUNS $head_sha after ${mins}m — ${found:-githubstatus.com lists no open Actions or Webhooks incident}"
  emitted=1
  urgent=1
}
rate_limited() {
  echo "${pfx}RATE-LIMITED — watch stopped: $(grep -iE -m1 'rate limit|HTTP 429' <<<"$errs")"
  exit 2
}

EV_ATTACH_TIMEOUT=${MONITOR_POLL_ATTACH_TIMEOUT:-5}
[[ "$EV_ATTACH_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || EV_ATTACH_TIMEOUT=5
EV_BASH_MAJOR=${MONITOR_POLL_BASH_MAJOR:-${BASH_VERSINFO[0]}}
[[ "$EV_BASH_MAJOR" =~ ^[0-9]+$ ]] || EV_BASH_MAJOR=${BASH_VERSINFO[0]}
if ((EV_BASH_MAJOR >= 4)); then
  EV_DRAIN_TIMEOUT=0.2
else
  EV_DRAIN_TIMEOUT=1
fi
ev_active=0
ev_fd_open=0
ev_pids=""
ev_npids=0
ev_wake=""
ev_review=""
ev_safety=0
ev_next_safety=0
ev_done=" "

ev_note_pid() {
  ev_pids+=" $1"
  ev_npids=$((ev_npids + 1))
}

ev_stop() {
  local p line ev_pr
  if [[ "$ev_fd_open" -eq 1 ]]; then
    while ((ev_npids < npr)) && IFS= read -r -t "$EV_ATTACH_TIMEOUT" line <&3; do
      ev_split "$line"
      [[ "$line" == __PID__:* ]] && ev_note_pid "${line#__PID__:}"
    done
    exec 3<&- 2>/dev/null || true
    ev_fd_open=0
  fi
  for p in $ev_pids; do
    kill "$p" 2>/dev/null || true
  done
  ev_pids=""
  ev_npids=0
  ev_active=0
}
trap ev_stop EXIT
trap 'ev_stop; exit 130' INT
trap 'ev_stop; exit 143' TERM

ev_listen() {
  {
    # shellcheck disable=SC2016 # $PPID expands inside sh
    printf '__PID__:%s\n' "${BASHPID:-$(sh -c 'echo "$PPID"')}"
    exec gh event listen --follow \
      --resource "https://github.com/$OWNER/$REPO/pull/$1" \
      --event "$GH_PR_EVENT_TYPES" 2>&1
  } | while IFS= read -r line || [[ -n "$line" ]]; do
    printf '%s %s\n' "$1" "$line"
  done
  printf '%s __END__\n' "$1"
}

ev_split() {
  ev_pr=${1%% *}
  line=${1#* }
  line=${line%$'\r'}
}

ev_is_limit_line() {
  case "$1" in
    *"subscription limit may have been reached"* | *"Subscription limit exceeded"*) return 0 ;;
    *"HTTP 422"*)
      case "$1" in
        *[Ss][Uu][Bb][Ss][Cc][Rr][Ii][Pp][Tt][Ii][Oo][Nn]*) return 0 ;;
        *) return 1 ;;
      esac
      ;;
    *) return 1 ;;
  esac
}

ev_prune_terminal_subscriptions() {
  local prune_script="$SCRIPT_DIR/terminal-pr-subscriptions.sh" id pruned=0
  [[ -f "$prune_script" ]] || return 1
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    gh event subscription delete "$id" >/dev/null 2>&1 && pruned=$((pruned + 1))
  done < <(bash "$prune_script" 2>/dev/null)
  ((pruned > 0))
}

ev_start() {
  local attempt=0 deadline rem line ev_pr attached n_attached pr hit_limit limit_pr
  while ((attempt < 2)); do
    attempt=$((attempt + 1))
    attached=" "
    n_attached=0
    hit_limit=0
    limit_pr=""
    exec 3< <(
      for pr in "${PRS[@]}"; do
        ev_listen "$pr" &
      done
      wait
    ) || return 0
    ev_fd_open=1
    deadline=$((SECONDS + EV_ATTACH_TIMEOUT))
    while true; do
      rem=$((deadline - SECONDS))
      ((rem > 0)) || break
      IFS= read -r -t "$rem" line <&3 || break
      ev_split "$line"
      if [[ "$line" == __PID__:* ]]; then
        ev_note_pid "${line#__PID__:}"
      elif [[ "$line" == __END__ ]]; then
        break
      # ErrSubscriptionLimit: https://github.com/cli/cli/blob/v2.107.0/pkg/cmd/event/client/client.go#L34
      elif ev_is_limit_line "$line"; then
        hit_limit=1
        limit_pr="$ev_pr"
        break
      elif [[ "$line" == *"Listening for events."* && "$attached" != *" $ev_pr "* ]]; then
        attached+="$ev_pr "
        n_attached=$((n_attached + 1))
        if ((n_attached == npr)); then
          ev_active=1
          return 0
        fi
      fi
    done
    ev_stop
    if ((hit_limit == 1)); then
      if ((attempt == 1)) && ev_prune_terminal_subscriptions; then
        continue
      fi
      [[ "$multi" -eq 0 ]] || printf 'PR #%s ' "$limit_pr"
      echo "EVENTS-LIMIT — gh rejected an event stream, possibly for the account's subscription limit; the watch polls every ${INTERVAL}s"
    fi
    return 0
  done
}

ev_is_finished_pr_end() {
  [[ "$line" == __END__ && "$ev_done" == *" $ev_pr "* ]]
}

ev_is_wakeup_line() {
  [[ "$1" == "{"* || "$1" == *"Listening for events."* ]]
}

ev_note_line() {
  ev_is_wakeup_line "$line" || return 0
  ev_wake+=" $ev_pr"
  [[ "$line" == *"com.github.pull_request.review.submitted.v1"* ]] && ev_review+=" $ev_pr"
  return 0
}

ev_due() {
  [[ "$ev_active" -ne 1 || "$poll" -eq 0 || "$ev_safety" -eq 1 || " $ev_wake " == *" $1 "* ]]
}

ev_read_timed_out() {
  local rc=$1 elapsed=$2 timeout=$3
  if ((EV_BASH_MAJOR >= 4)); then
    ((rc > 128))
  else
    ((rc != 0 && elapsed >= timeout))
  fi
}

ev_wait() {
  local line rc drained rem c_rem confirm_at t0 ev_pr
  ev_wake=""
  ev_review=""
  ev_safety=0
  if [[ "$ev_active" -ne 1 ]]; then
    sleep "$INTERVAL"
    return 0
  fi
  confirm_at=0
  ((settle_confirm == 1)) && confirm_at=$((SECONDS + INTERVAL))
  while true; do
    rem=$((ev_next_safety - SECONDS))
    if ((settle_confirm == 1)); then
      c_rem=$((confirm_at - SECONDS))
      ((c_rem < rem)) && rem=$c_rem
    fi
    if ((rem <= 0)); then
      ev_safety=1
      return 0
    fi
    t0=$SECONDS
    rc=0
    IFS= read -r -t "$rem" line <&3 || rc=$?
    if ((rc == 0)); then
      ev_split "$line"
      ev_is_finished_pr_end && continue
      if [[ "$line" != __END__ ]]; then
        ev_is_wakeup_line "$line" || continue
        ev_note_line
        drained=0
        while ((drained < 50)); do
          t0=$SECONDS
          rc=0
          IFS= read -r -t "$EV_DRAIN_TIMEOUT" line <&3 || rc=$?
          if ((rc == 0)); then
            ev_split "$line"
            drained=$((drained + 1))
            ev_is_finished_pr_end && continue
            if [[ "$line" == __END__ ]]; then
              ev_stop
              break
            fi
            ev_note_line
          else
            ev_read_timed_out "$rc" $((SECONDS - t0)) "$EV_DRAIN_TIMEOUT" || ev_stop
            break
          fi
        done
        if ((SECONDS >= ev_next_safety)); then
          ev_safety=1
        fi
        return 0
      fi
    elif ev_read_timed_out "$rc" $((SECONDS - t0)) "$rem"; then
      ev_safety=1
      return 0
    fi
    ev_stop
    sleep "$INTERVAL"
    return 0
  done
}

for ((i = 0; i < npr; i++)); do
  pr_load "$i"
  load_baseline
  last_comment_ts=$proc_start prev_threads="" prev_mergeable_state="" pv_base="" pv_on=0
  cache_open
  pr_save "$i"
done

if [[ "$USE_EVENTS" -eq 1 && -z "$SNAPSHOT_FILE" && "$VERDICT_ONLY" -eq 0 ]]; then
  ev_start
fi

poll_pr() {
  closed=0 threads_read=0
  errs=""
  mergeable_state=""
  if cget "repos/$OWNER/$REPO/pulls/$PR_NUMBER" &&
    pr=$(printf '%s' "$out" | jq -r '"\(if .merged then "MERGED" elif .state == "closed" then "CLOSED" else "OPEN" end) \(.head.sha) \(.base.ref) \(.base.repo.default_branch) \(.base.repo.full_name) \(.head.ref) \(.mergeable_state // "")"'); then
    read -r state head_sha base_ref default_branch base_repo head_ref mergeable_state <<<"${pr//$'\r'/}"
  elif grep -qiE 'rate limit|HTTP 429' <<<"$errs"; then
    rate_limited
  fi
  if [[ "$state" == "MERGED" || "$state" == "CLOSED" ]]; then
    [[ -z "$cache_dir" ]] || find "$cache_dir" -delete 2>/dev/null
    echo "PR #$PR_NUMBER $state — watch complete"
    closed=1 emitted=1 urgent=1
    return 0
  fi
  if [[ -z "$SNAPSHOT_FILE" && "$VERDICT_ONLY" -eq 0 && -n "${mergeable_state:-}" && "$mergeable_state" != "unknown" ]]; then
    if [[ "$poll" -gt 0 && "$mergeable_state" == "dirty" && "$prev_mergeable_state" != "dirty" ]]; then
      echo "${pfx}MERGE-CONFLICT mergeable_state=dirty"
      emitted=1
      urgent=1
    fi
    prev_mergeable_state="$mergeable_state"
  fi
  if [[ "$VERDICT_ONLY" -eq 1 ]]; then
    if [[ -z "${head_sha:-}" ]] || ! verdict_read; then
      echo "${pfx}PR-VERIFY-UNREAD — $(grep -m1 . <<<"$errs")"
      return 1
    fi
    if [[ "$pv_on" -eq 0 ]]; then
      echo "${pfx}PR-VERIFY off — the base branch has no .github/workflows/pr-verify.yml"
    elif [[ -z "$pv_now" ]]; then
      echo "${pfx}PR-VERIFY none $head_sha"
    else
      while IFS= read -r key; do [[ -n "$key" ]] && pv_print "$key"; done <<<"$pv_now"
    fi
    return 0
  fi

  checks_ok=0
  if [[ -n "${head_sha:-}" ]]; then
    read_into bash "${SCRIPT_DIR%/*/*/*}/lib/gh-reads-checks.sh" commit-checks "$OWNER/$REPO" "$head_sha"
    case $? in
      0) checks_ok=1 ;;
      75) [[ -n "$SNAPSHOT_FILE" ]] || rate_limited ;;
      *) [[ -n "$SNAPSHOT_FILE" ]] || ! grep -qiE 'rate limit|HTTP 429' <<<"$errs" || rate_limited ;;
    esac
  fi
  if [[ "$checks_ok" -eq 1 ]]; then
    if rows=$(printf '%s' "$out" | jq -r "$SHOWN"'"\(.kind)\t\(.name | shown): \(.bucket)\t\(.workflow | shown)\t\(.id)"'); then
      rows=$(tr -d '\r' <<<"$rows")
      run_rows=$(awk -F'\t' '$1 == "run" {print $2}' <<<"$rows")
      cur_checks=$(cut -f2 <<<"$rows" | grep -v ': pending$' | sort)
    else
      checks_ok=0
    fi
  fi
  if [[ -n "$SNAPSHOT_FILE" ]]; then
    if [[ "$checks_ok" -ne 1 ]]; then
      echo "${pfx}SNAPSHOT-FAILED — checks read failed; no snapshot written"
      return 1
    fi
    pv_now=""
    if pv_wanted && ! verdict_read; then pv_now=""; fi
    snap=$(pr_file "$SNAPSHOT_FILE")
    printf '%s\n%s\n%s' "$SNAPSHOT_MARK" "$cur_checks" "$pv_now" >"$snap.tmp" &&
      mv "$snap.tmp" "$snap"
    return $?
  fi
  settled_pass=0
  settled_fail=0
  if [[ "$head_seen" != "$head_sha" ]]; then
    settled_streak=0
  fi
  if [[ "$checks_ok" -eq 1 ]]; then
    if [[ "$baselined" -eq 1 && "$cur_checks" != "$prev_checks" ]]; then
      emit_checks < <(comm -13 <(echo "$prev_checks") <(echo "$cur_checks") | grep -E "$CHECK_RE")
    fi
    prev_checks=$(grep -vxF -f <(cut -f1 <<<"$held" | grep .) <<<"$cur_checks")
    baselined=1
    outage_check
    if [[ -n "$rows" && -z "$held" ]] && ! grep -q ': pending$' < <(cut -f2 <<<"$rows"); then
      settled_streak=$((${settled_streak:-0} + 1))
      settled_pass=$(grep -c ': pass$' < <(cut -f2 <<<"$rows") || true)
      settled_fail=$(grep -cE ': (fail|cancel)$' < <(cut -f2 <<<"$rows") || true)
    else
      settled_streak=0
    fi
  else
    settled_streak=0
  fi
  if [[ -n "${head_sha:-}" ]] && pv_wanted && verdict_read; then
    while IFS= read -r key; do
      [[ -n "$key" ]] || continue
      grep -qxF -- "$key" <<<"$pv_seen" && continue
      pv_seen+=$'\n'$key
      [[ "$pv_based" -eq 1 ]] || continue
      pv_print "$key"
      emitted=1
      urgent=1
    done <<<"$pv_now"
    pv_based=1
  fi

  now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  fetch_ok=1
  for surface in "issues/$PR_NUMBER/comments?since=$watch_start&" "pulls/$PR_NUMBER/comments?since=$watch_start&" \
    "pulls/$PR_NUMBER/reviews?"; do
    # shellcheck disable=SC2016 # $ts is a jq variable
    case "$surface" in
      issues/*)
        row='select(.updated_at >= $ts) | (if (.user.login // "") == "chatgpt-codex-connector[bot]" and (.user.type // "Bot") == "Bot" and ((.body // "") | (contains("codex-review-state:v1") and (contains("\"has_any_findings\":false") or (contains("\"status\":\"running\"") and contains("\"has_any_findings\":null"))) and (contains("\"has_any_findings\":true") | not) and (contains("\"has_unresolved_findings\":true") | not))) then "0" else "1" end) + "\tCOMMENT \(.user.login) #\(.id)"'
        ;;
      */comments*) row='select(.updated_at >= $ts) | "INLINE-COMMENT \(.user.login) #\(.id)"' ;;
      *) row='select(.submitted_at > $ts) | "REVIEW \(.user.login) [\(.state)] #\(.id)"' ;;
    esac
    if ! cget "repos/$OWNER/$REPO/${surface}per_page=$per_page" defer; then
      fetch_ok=0
    elif [[ "$fresh" -eq 0 ]]; then
      :
    elif new=$(printf '%s' "$out" | jq -r --arg ts "$last_comment_ts" ".[] | $row"); then
      cache_commit
      if [[ "$surface" == issues/* ]]; then
        emit_comment_lines <<<"${new//$'\r'/}"
      else
        emit_lines <<<"${new//$'\r'/}"
      fi
    else fetch_ok=0; fi
  done
  [[ "$fetch_ok" -eq 1 ]] && last_comment_ts="$now"

  if ((poll % 4 == 0 || ev_safety == 1)) || [[ " $ev_review " == *" $PR_NUMBER "* ]]; then
    read_into bash "$THREADS_SCRIPT" "$OWNER/$REPO#$PR_NUMBER"
    cur_threads=$(printf '%s\n' "$out" |
      awk 'NR == 1 && /^THREADS_(OK|BLOCKED) unresolved=/ { sub(/.*unresolved=/, ""); sub(/[^0-9].*/, ""); print }')
    cur_threads=${cur_threads:-THREADS_UNPROVEN}
    if [[ "$cur_threads" != "$prev_threads" ]]; then
      if [[ "$poll" -gt 0 ]]; then
        echo "${pfx}REVIEW-THREADS unresolved=$cur_threads"
        emitted=1
        if ! [[ "$cur_threads" =~ ^[0-9]+$ && "$prev_threads" =~ ^[0-9]+$ && "$cur_threads" -lt "$prev_threads" ]]; then
          urgent=1
        fi
      fi
      prev_threads="$cur_threads"
    fi
    threads_read=1
  fi
  if grep -qiE 'rate limit|HTTP 429' <<<"$errs"; then
    rate_limited
  fi
  return 0
}

if [[ -n "$SNAPSHOT_FILE" || "$VERDICT_ONLY" -eq 1 ]]; then
  status=0
  for ((i = 0; i < npr; i++)); do
    pr_load "$i"
    poll_pr || status=$?
  done
  exit "$status"
fi

open_prs=$npr
pr_closed=()
pr_settled_streak=()
pr_settled_pass=()
pr_settled_fail=()
while true; do
  round_full=1
  urgent=0
  for ((i = 0; i < npr; i++)); do
    [[ "${pr_closed[i]:-0}" -eq 1 ]] && continue
    pr_load "$i"
    settled_streak=${pr_settled_streak[i]:-0}
    if ! ev_due "$PR_NUMBER"; then
      round_full=0
      continue
    fi
    poll_pr
    pr_settled_streak[i]=$settled_streak
    pr_settled_pass[i]=$settled_pass
    pr_settled_fail[i]=$settled_fail
    [[ "$threads_read" -eq 1 || "$closed" -eq 1 ]] || round_full=0
    pr_save "$i"
    if [[ "$closed" -eq 1 ]]; then
      pr_closed[i]=1
      ev_done+="$PR_NUMBER "
      open_prs=$((open_prs - 1))
    fi
  done
  ((round_full == 1)) && ev_next_safety=$((SECONDS + SAFETY_INTERVAL))
  ((open_prs > 0)) || exit 0
  if [[ "$UNTIL_SETTLED" -eq 1 ]]; then
    [[ "$urgent" -eq 1 ]] && exit 0
    all_settled=1
    for ((i = 0; i < npr; i++)); do
      [[ "${pr_closed[i]:-0}" -eq 1 ]] && continue
      ((${pr_settled_streak[i]:-0} >= SETTLE_POLLS)) || {
        all_settled=0
        break
      }
    done
    if [[ "$all_settled" -eq 1 ]]; then
      for ((i = 0; i < npr; i++)); do
        [[ "${pr_closed[i]:-0}" -eq 1 ]] && continue
        pr_load "$i"
        echo "${pfx}SETTLED $head_sha pass=${pr_settled_pass[i]:-0} fail=${pr_settled_fail[i]:-0}"
      done
      exit 0
    fi
  fi
  [[ "$ONCE" -eq 1 && "$emitted" -eq 1 ]] && exit 0
  settle_confirm=0
  if [[ "$UNTIL_SETTLED" -eq 1 ]]; then
    for ((i = 0; i < npr; i++)); do
      [[ "${pr_closed[i]:-0}" -eq 1 ]] && continue
      if ((${pr_settled_streak[i]:-0} > 0 && ${pr_settled_streak[i]:-0} < SETTLE_POLLS)); then
        settle_confirm=1
        break
      fi
    done
  fi
  poll=$((poll + 1))

  ev_wait
done
