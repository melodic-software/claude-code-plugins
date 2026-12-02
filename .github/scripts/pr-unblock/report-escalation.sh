#!/usr/bin/env bash
# Exit: 0 when escalated or already escalated; 1 on bad input or API failure.
set -euo pipefail
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

die() {
  printf 'report-escalation.sh: %s\n' "$*" >&2
  exit 1
}

routes=$(dirname "${BASH_SOURCE[0]}")/escalation-routes.json

need_head_and_repo() {
  [[ ${HEAD_SHA:-} =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]] || die "HEAD_SHA is not a commit id"
  [[ ${GITHUB_REPOSITORY:-} =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "GITHUB_REPOSITORY is not owner/repo"
}

set_context() {
  if [[ $1 == resolve-conflicts ]]; then context=pr-unblock/conflict; else context=pr-unblock/$1; fi
}

post_status() {
  local args=(-f "state=$2" -f "context=$1" -f "description=$3")
  [[ -z ${TARGET_URL:-} ]] || args+=(-f "target_url=$TARGET_URL")
  gh api -X POST "repos/$GITHUB_REPOSITORY/statuses/$HEAD_SHA" "${args[@]}" >/dev/null
}

leave_queue() {
  local queries answer entry outcome number=${PR_NUMBER:-} repo=${GITHUB_REPOSITORY:-}
  if ! queries=$(QUEUE_MODULE="$(dirname "${BASH_SOURCE[0]}")/address-feedback.mjs" node --input-type=module -e '
    const { pathToFileURL } = await import("node:url");
    const m = await import(pathToFileURL(process.env.QUEUE_MODULE).href);
    process.stdout.write(JSON.stringify({ read: m.QUEUE_ENTRY_QUERY, dequeue: m.DEQUEUE_MUTATION }));'); then
    outcome=refused:queries-unread
    echo "::warning::#$number: the merge-queue queries did not load; it was not dequeued"
  elif ! answer=$(gh api graphql -f "query=$(jq -r .read <<<"$queries")" -f "owner=${repo%/*}" -f "name=${repo#*/}" -F "pr=$number") ||
    ! entry=$(jq -er '.data.repository.pullRequest | select(.id | type == "string") | [.id, (.mergeQueueEntry != null)] | @tsv' <<<"$answer"); then
    outcome=refused:read-failed
    echo "::warning::#$number: its merge-queue entry did not read; it was not dequeued"
  elif [[ ${entry#*$'\t'} != true ]]; then
    outcome=not-queued
  elif gh api graphql -f "query=$(jq -r .dequeue <<<"$queries")" -f "id=${entry%%$'\t'*}" >/dev/null; then
    outcome=dequeued
  else
    outcome=refused:dequeue-failed
    echo "::warning::#$number: could not dequeue it; ci-status still fails its merge group on $1"
  fi
  echo "::notice title=hold-label-dequeue::pr=$number label=$1 outcome=$outcome"
}

retried_refusal() {
  local jobs ids id notes annotations='{}'
  [[ ${GITHUB_RUN_ID:-} =~ ^[1-9][0-9]*$ ]] || return 1
  jobs=$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs?filter=latest&per_page=100") || return 1
  ids=$(jq -er '[.jobs[] | select((.name == "Publish Feedback / Run" or .name == "publish-feedback / run") and .conclusion == "failure") | .id | select(type == "number")] | .[]' <<<"$jobs") || return 1
  for id in $ids; do
    notes=$(gh api "repos/$GITHUB_REPOSITORY/check-runs/$id/annotations?per_page=100") || return 1
    annotations=$(jq -c --arg id "$id" --argjson notes "$notes" '. + {($id): $notes}' <<<"$annotations") || return 1
  done
  rounds=$(gh api "repos/$GITHUB_REPOSITORY/commits/${HEAD_SHA:-}/check-runs?check_name=pr-unblock-address-feedback%20%2F%20address-feedback&per_page=100") || return 1
  earlier_rounds=$(gh api "repos/$GITHUB_REPOSITORY/commits/${HEAD_SHA:-}/check-runs?check_name=pr-unblock%20%2F%20address-feedback&per_page=100") || return 1
  # shellcheck disable=SC2016 # a JavaScript template literal, not a shell expansion
  REFIRE_MODULE="$(dirname "${BASH_SOURCE[0]}")/../pr-merge/refire-refused.mjs" WORKFLOW_REF="${GITHUB_WORKFLOW_REF:-}" DISPATCH_MODULE="$(dirname "${BASH_SOURCE[0]}")/feedback-dispatch.mjs" JOBS="$jobs" ANNOTATIONS="$annotations" ROUNDS="[$rounds,$earlier_rounds]" node --input-type=module -e '
    const { pathToFileURL } = await import("node:url");
    const { LANES, tokenRefusal } = await import(pathToFileURL(process.env.REFIRE_MODULE).href);
    const { DEFAULTS, SWEEP_HEAD_CAP } = await import(pathToFileURL(process.env.DISPATCH_MODULE).href);
    const notes = JSON.parse(process.env.ANNOTATIONS);
    const lane = LANES[/\.github\/workflows\/([^/@]+)@/.exec(process.env.WORKFLOW_REF)?.[1]];
    const why = await tokenRefusal({ jobs: JSON.parse(process.env.JOBS).jobs, readAnnotations: async (id) => notes[id] ?? [], lane, activity: "address-feedback" });
    if (why === null || why.kind === "transient") process.exit(1);
    // The URLs name the checks; a renamed one reads no rounds, so post.
    if (DEFAULTS.checkName !== "pr-unblock-address-feedback / address-feedback" || DEFAULTS.earlierCheckName !== "pr-unblock / address-feedback") process.exit(1);
    const names = [DEFAULTS.checkName, DEFAULTS.earlierCheckName];
    const rounds = JSON.parse(process.env.ROUNDS).flatMap((read) => read.check_runs ?? []).filter((c) => names.includes(c.name) && c.app?.id === DEFAULTS.appId).length;
    if (rounds >= SWEEP_HEAD_CAP) process.exit(1);
    process.stdout.write(`workflow-modified, ${why.path}`);' 2>/dev/null
}

if [[ ${1:-} == clear ]]; then
  need_head_and_repo
  jq -e --arg a "${ACTIVITY:-}" 'any(.[]; .activity == $a)' "$routes" >/dev/null || die "ACTIVITY is not an activity the table routes"
  set_context "$ACTIVITY"
  gh_error=$(mktemp)
  trap 'rm -f "$gh_error"' EXIT
  if ! statuses=$(gh api --paginate "repos/$GITHUB_REPOSITORY/commits/$HEAD_SHA/statuses?per_page=100" 2>"$gh_error"); then
    message=$(<"$gh_error")
    message=${message//'%'/%25}
    message=${message//$'\r'/%0D}
    message=${message//$'\n'/%0A}
    echo "::error::cannot read the statuses of $HEAD_SHA: $message"
    exit 1
  fi
  state=$(jq -rs --arg c "$context" \
    '[.[][] | select(.context == $c and .creator.login == "github-actions[bot]")][0].state // ""' <<<"$statuses")
  if [[ $state != failure && $state != error ]]; then
    echo "no failing $context on $HEAD_SHA to clear"
    exit 0
  fi
  cleared_by=${CLEAR_DESCRIPTION:-The lane ran again on this head and did not stop}
  post_status "$context" success "${cleared_by//[$'\r\n']/ }"
  echo "cleared $context on $HEAD_SHA"
  exit 0
fi
[[ ${ESCALATION_REASON:-} =~ ^[a-z]+(-[a-z]+)*$ ]] || die "unknown escalation reason [${ESCALATION_REASON:-}]"
entry=$(jq -c --arg r "$ESCALATION_REASON" 'if has($r) then .[$r] else null end' "$routes") || die "cannot read $routes"
if [[ $entry == null ]]; then
  why="the lane stopped on a reason its routing table does not list, so a person decides"
  activity='' route=hold session_label='' owner_reason=''
else
  why=$(jq -er '.why | strings' <<<"$entry") || die "no why for $ESCALATION_REASON in $routes"
  activity=$(jq -er '.activity | strings' <<<"$entry") || die "no activity for $ESCALATION_REASON in $routes"
  route=$(jq -er '.route | select(. == "hold" or . == "fail")' <<<"$entry") || die "no route for $ESCALATION_REASON in $routes"
  session_label=$(jq -er --arg route "$route" 'if has("label") then .label | strings | select(test("^[a-z]+(-[a-z]+)*$") and $route == "fail") else "" end' <<<"$entry") ||
    die "the label for $ESCALATION_REASON in $routes is not a label name on a fail route"
  owner_reason=$(jq -er --arg route "$route" 'if has("owner-reason") then ."owner-reason" | strings | select(test("^[a-z]+$") and $route == "hold") else "" end' <<<"$entry") ||
    die "the owner-reason for $ESCALATION_REASON in $routes is not a code on a hold route"
fi
[[ ${PR_NUMBER:-} =~ ^[1-9][0-9]*$ ]] || die "PR_NUMBER is not a pull request number"
need_head_and_repo

case ${1:-} in
  '') ;;
  status)
    if [[ $route != fail ]]; then
      echo "no status for $ESCALATION_REASON: it holds for a person"
      exit 0
    fi
    # shellcheck disable=SC2310 # retried_refusal returns 1 itself on every failed read
    if [[ $ESCALATION_REASON == feedback-publish-failed ]] && refusal=$(retried_refusal); then
      echo "::notice title=report-stop-status::no status for $ESCALATION_REASON: the reply job's lane token was refused ($refusal), and a retry takes this head"
      [[ -z ${GITHUB_OUTPUT:-} ]] || echo "status-withheld=true" >>"$GITHUB_OUTPUT"
      exit 0
    fi
    set_context "$activity"
    if [[ $ESCALATION_REASON == unresolved-conflict ]]; then
      description='Conflicts with the base branch; CI does not run until they are resolved'
    else
      description="Lane stopped: $ESCALATION_REASON; checked again on a new head"
    fi
    post_status "$context" failure "$description"
    echo "posted $context failure on $HEAD_SHA"
    exit 0
    ;;
  *) die "unknown mode [$1]" ;;
esac

bot=${LANES_BOT_LOGIN:-melodic-automation-lanes[bot]}
issue="repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER"
dispatch="gh workflow run pr-unblock-$activity.yml -R $GITHUB_REPOSITORY -f pr-number=$PR_NUMBER"
tracker=${TRACKER_CONFIG:-.base/docs/conventions/work-items.yaml}
label=needs-human
if [[ -f $tracker ]]; then
  if [[ $tracker == *.yaml ]]; then
    binding=$(yq -o=json -I=0 '.tracker' "$tracker") || die "cannot read the human-gated role label from $tracker"
  else
    binding=$(<"$tracker")
  fi
  label=$(jq -er '.config.role_labels // {}
    | if has("human-gated") then .["human-gated"] | strings | select(length > 0) else "needs-human" end' <<<"$binding") ||
    die "cannot read the human-gated role label from $tracker"
fi

if [[ $route == hold ]]; then
  marker='<!-- work-items:escalation lane=pr-unblock kind=escalated -->'
  key_line="<!-- pr-unblock resume-key=$HEAD_SHA -->"
  reason_lines=$(STOP_REASON_MODULE="$(dirname "${BASH_SOURCE[0]}")/../lib/stop-reason.mjs" OWNER_REASON=$owner_reason node --input-type=module -e '
    const { pathToFileURL } = await import("node:url");
    const m = await import(pathToFileURL(process.env.STOP_REASON_MODULE).href);
    const code = process.env.OWNER_REASON;
    const [marker, line] = code ? m.personReasonLines("pr-unblock", code) : [];
    process.stdout.write([marker, m.holdReasonMarker("pr-unblock", code || "intent"), line].filter(Boolean).join("\n"));') ||
    die "cannot write the reason lines for $ESCALATION_REASON"
  labeled=$(gh api "$issue" | jq --arg l "$label" '[.labels[].name] | index($l) != null')
  if [[ $labeled == true ]]; then
    marked=$(gh api --paginate "$issue/comments?per_page=100" | jq -s --arg bot "$bot" --arg m "$marker" --arg k "$key_line" \
      --arg r "\`$ESCALATION_REASON\`" \
      '[add[] | select(.user.login == $bot) | (.body // "") | split("\n") | map(rtrimstr("\r"))
        | select(.[0] == $m and (.[1] // "") == $k and any(.[]; . == "- Lane code: \($r)" or . == "- Reason: \($r)"))] | length > 0')
    if [[ $marked == true ]]; then
      echo "already escalated $ESCALATION_REASON for resume key $HEAD_SHA"
      exit 0
    fi
  fi
else
  marker="<!-- pr-unblock:lane-stopped activity=$activity -->"
  set_context "$activity"
  existing=$(gh api --paginate "$issue/comments?per_page=100" | jq -sc --arg bot "$bot" --arg m "$marker" \
    '[add[] | select(.user.login == $bot and ((.body // "") | split("\n")[0] | rtrimstr("\r")) == $m)] | last // {} | {id, body}')
fi

details=''
if [[ $ESCALATION_REASON == feedback-not-converging || $ESCALATION_REASON == feedback-question-* ]]; then
  # shellcheck disable=SC2016  # GraphQL variables, not shell expansions
  query='query($owner: String!, $name: String!, $number: Int!, $endCursor: String) { repository(owner: $owner, name: $name) { pullRequest(number: $number) {
    author { login } reviewThreads(first: 100, after: $endCursor) { nodes { isResolved path line comments(first: 1) { nodes { url } } } pageInfo { hasNextPage endCursor } } } } }'
  MAX_THREAD_PAGES=10
  nodes='[]' cursor='' unread=false read_ok=true lane_pr=false
  for ((page_n = 1; ; page_n++)); do
    args=(-f query="$query" -f owner="${GITHUB_REPOSITORY%%/*}" -f name="${GITHUB_REPOSITORY#*/}" -F number="$PR_NUMBER")
    [[ -n $cursor ]] && args+=(-f endCursor="$cursor")
    if ! page=$(gh api graphql "${args[@]}") ||
      ! nodes=$(jq -ce --argjson acc "$nodes" '$acc + .data.repository.pullRequest.reviewThreads.nodes' <<<"$page") ||
      ! next=$(jq -er '.data.repository.pullRequest.reviewThreads.pageInfo | if .hasNextPage then .endCursor else "" end' <<<"$page"); then
      read_ok=false
      break
    fi
    if ((page_n == 1)) && [[ $(jq -r '.data.repository.pullRequest.author.login // ""' <<<"$page") == "${bot%\[bot\]}" ]]; then
      lane_pr=true
    fi
    [[ -n $next ]] || break
    if ((page_n >= MAX_THREAD_PAGES)); then
      unread=true
      break
    fi
    cursor=$next
  done
  if [[ $read_ok == true ]] && threads=$(jq -er --argjson unread "$unread" '[.[] | select(.isResolved == false)
      | "- `\((.path // "") | gsub("[`<>]"; "") | gsub("[\r\n]+"; " "))\(if .line then ":\(.line)" else "" end)`: \(.comments.nodes[0].url // "")"]
      | (.[:20] + (if length > 20 then ["- and \(length - 20) more"] else [] end)
        + (if $unread then ["- review threads past the first 1,000 were not read; see the pull request'"'"'s Files changed tab"] else [] end))
      | join("\n")' <<<"$nodes"); then
    [[ -n $threads ]] || threads='- none open now'
  else
    threads='- the open review threads could not be read; see the pull request'"'"'s Files changed tab'
  fi
  if [[ $ESCALATION_REASON == feedback-not-converging ]]; then
    details=$'\n'"Open review threads:"$'\n\n'"$threads"$'\n'
  else
    details=$'\n<details>\n<summary>Open review threads: the disputed finding is one of them</summary>\n\n'"$threads"$'\n\n</details>'
  fi
elif [[ $ESCALATION_REASON == feedback-incomplete ]]; then
  round_marker='<!-- pr-unblock:address-feedback-round -->'
  discussion="${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY/pull/$PR_NUMBER#discussion_r"
  # shellcheck disable=SC2016  # jq string interpolation, not shell expansions
  if threads=$(gh api --paginate "$issue/comments?per_page=100" | jq -sr --arg bot "$bot" --arg m "$round_marker" \
    --arg on " on $HEAD_SHA." --arg url "$discussion" \
    '[add[] | select(.user.login == $bot) | (.body // "") | split("\n") | map(rtrimstr("\r"))
      | select(.[0] == $m and any(.[]; endswith($on)))] | last // []
      | [.[] | (capture("^- `(?<id>PRRT_[A-Za-z0-9_-]{1,100})` \\(root comment (?<c>[1-9][0-9]{0,18})\\)$") | "- `\(.id)`: \($url)\(.c)"),
        select(test("^- and [1-9][0-9]* more$"))]
      | join("\n")'); then
    [[ -n $threads ]] || threads='- none named in the lane'"'"'s round record on this head; the run'"'"'s publish-feedback log names them'
  else
    threads='- the lane'"'"'s round record could not be read; the run'"'"'s publish-feedback log names them'
  fi
  details=$'\n'"Kept review threads with no disposition:"$'\n\n'"$threads"$'\n'
fi

body=$(mktemp)
trap 'rm -f "$body"' EXIT

if [[ $route == fail ]]; then
  run_line=''
  if [[ ${GITHUB_RUN_ID:-} =~ ^[1-9][0-9]*$ ]]; then
    run_line="- Run: ${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"$'\n'
  fi
  labels_line='sets no label; the run'
  if [[ -n $session_label ]]; then
    labels_line="labels it \`$session_label\` for a session builder, who makes the change this lane cannot; the run"
  fi
  more=''
  next_text='When a retry on this head can change the outcome, the lane runs one on its own, up to its per-head cap, and edits this comment if it stops again; a run that does not stop clears the status. When no retry can (a review thread the lane does not take or settle, or a failing check after the retries are spent), a person resolves the threads or gets the checks green, then dispatches the workflow below: that run finds the cause gone and clears the status. On a pull request the lanes App opened, the dispatchers start that run, up to three times per stop; on any other, a person does. A new commit to the branch starts clean.'
  if [[ $ESCALATION_REASON == feedback-not-converging && ${lane_pr:-false} == true ]]; then
    next_text="The pr-merge lane closes this pull request on its next run and re-admits its issue for a fresh attempt. To keep it open for one more round, first add \`$label\`, which holds the close but not a requested round, then reply on a thread, from an account with write access, starting \`PR-fix lane: please fix this finding\`. \`do-not-merge\` holds the close too, but it also stops the lane's rounds, so with it a person resolves the threads and dispatches the workflow below before removing it."
  elif [[ $ESCALATION_REASON == feedback-not-converging ]]; then
    more=" A reply on a thread, from an account with write access, starting \`PR-fix lane: please fix this finding\` grants one more round on that thread."
  fi
  cat >"$body" <<EOF
$marker
### pr-unblock / $activity
Stopped: $why.

- Reason: \`$ESCALATION_REASON\`
- Head: \`$HEAD_SHA\`
- Status: the lane $labels_line ends in a failing \`$context\` status on this head.
$run_line
<details>
<summary>How the lane runs it again</summary>
$details
$next_text$more

To run it again on this head now, dispatch the \`pr-unblock-$activity\` workflow:

\`\`\`sh
$dispatch
\`\`\`

</details>
EOF
  if [[ -n $session_label ]] && [[ $(gh api "$issue" | jq --arg l "$session_label" '[.labels[].name] | index($l) != null') != true ]]; then
    gh api -X POST "$issue/labels" -f "labels[]=$session_label" >/dev/null
  fi
  id=$(jq -r '.id // empty' <<<"$existing")
  if [[ -n $id && $(jq -r '.body // ""' <<<"$existing" | tr -d '\r') == "$(cat "$body")" ]]; then
    echo "already reported $ESCALATION_REASON on $HEAD_SHA"
    exit 0
  fi
  if [[ -n $id ]]; then
    [[ $id =~ ^[1-9][0-9]*$ ]] || die "the lane-stopped comment id is not a number"
    gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/comments/$id" -F "body=@$body" >/dev/null
    echo "stopped: $ESCALATION_REASON on $HEAD_SHA, comment $id edited"
    exit 0
  fi
  gh api -X POST "$issue/comments" -F "body=@$body" >/dev/null || die "cannot post the lane-stopped comment"
  echo "stopped: $ESCALATION_REASON on $HEAD_SHA, ${session_label:-no} label"
  exit 0
fi

if [[ -n $activity ]]; then
  resume="- To resume: deal with the reason above, remove the \`$label\` label (and \`do-not-merge\`, if set), then dispatch the \`pr-unblock-$activity\` workflow:"$'\n\n```sh\n'"$dispatch"$'\n```'
else
  resume="- To resume: deal with the reason above, then remove the \`$label\` label (and \`do-not-merge\`, if set)."
fi
{
  printf '%s\n%s\n' "$marker" "$key_line"
  grep '^<!--' <<<"$reason_lines"
  printf '### pr-unblock / report-escalation\nHeld for a person: %s.\n' "$why"
  grep -v '^<!--' <<<"$reason_lines" || true
} >"$body"
cat >>"$body" <<EOF

- Lane code: \`$ESCALATION_REASON\`
- Resume key: \`$HEAD_SHA\` (the head the lane stopped on)
$resume
$details
EOF

if [[ $labeled != true ]]; then
  gh api -X POST "$issue/labels" -f "labels[]=$label" >/dev/null
  leave_queue "$label"
fi
gh api -X POST "$issue/comments" -F "body=@$body" >/dev/null || die "cannot post the escalation comment; the $label label is on"
echo "escalated: $ESCALATION_REASON, label $label, resume key $HEAD_SHA"
