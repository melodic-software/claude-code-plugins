#!/usr/bin/env bash
# shellcheck disable=SC2310 # green intentionally returns non-zero inside if guard
set -euo pipefail
shopt -s inherit_errexit

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"

identity="$(gh api -H 'Accept: application/vnd.github.raw' \
  "repos/$GITHUB_REPOSITORY/contents/.github/automation-lanes.json?ref=main" |
  jq -r '.agentIdentity // ""')" || identity=''
filers=(github-actions%5Bbot%5D)
if [[ "$identity" =~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$ ]]; then
  filers+=("${identity%\[bot\]}%5Bbot%5D")
else
  echo "::warning::merge.agent-identity '$identity' could not be read or is no App login: its records are not closed"
  identity=''
fi
lift_tool=.base/plugins/source-control/skills/babysit-prs/scripts/babysit_lift.py
if [[ -f "$lift_tool" ]]; then
  python3 "$lift_tool" close --repo "$GITHUB_REPOSITORY" --identity "$identity" ||
    echo "::warning::the lifted records could not be closed"
fi
if ! tip="$(gh api "repos/$GITHUB_REPOSITORY/git/ref/heads/main" --jq .object.sha)" ||
  [[ ! "$tip" =~ ^[0-9a-f]{40}$ ]]; then
  echo "::warning::main's tip could not be read: no record closed"
  exit 0
fi
policy="$(gh api -H 'Accept: application/vnd.github.raw' \
  "repos/$GITHUB_REPOSITORY/contents/plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py?ref=main")" || policy=''
span_days="$(sed -n 's/^GREEN_SPAN = timedelta(days=\([1-9][0-9]*\))$/\1/p' <<<"$policy")"
spans="$(sed -n 's/^GREEN_SPANS = \([1-9][0-9]*\)$/\1/p' <<<"$policy")"
if [[ ! "$span_days" =~ ^[1-9][0-9]*$ || ! "$spans" =~ ^[1-9][0-9]*$ ]]; then
  echo "::warning::GREEN_SPAN or GREEN_SPANS could not be read from babysit_merge_policy.py: no record closed"
  exit 0
fi
span_s=$((span_days * 86400))
now="$(date -u +%s)"
green() {
  local event page runs n
  for event in schedule workflow_dispatch; do
    for page in 1 2 3 4 5 6; do
      if [[ "$page" -eq 6 ]]; then
        echo "::warning::more than 5 pages of green $event runs from $1 to $2" >&2
        return 1
      fi
      runs="$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/pr-require-checks.yml/runs?branch=main&event=$event&status=success&created=$1..$2&per_page=100&page=$page")" || return 1
      jq -r --arg e "$event" --arg repo "$GITHUB_REPOSITORY" --arg after "$3" '.workflow_runs[]
        | select(.event == $e and .conclusion == "success" and .run_attempt == 1
          and .head_branch == "main" and .head_repository.full_name == $repo
          and ((.head_sha // "") | test("^[0-9a-f]{40}$")) and .created_at > $after
          and ($e == "schedule" or (.actor.login == "github-actions[bot]"
            and .triggering_actor.login == "github-actions[bot]")))
        | "\(.created_at) \(.head_sha) \(.html_url)"' <<<"$runs" || return 1
      n="$(jq '.workflow_runs | length' <<<"$runs")" || return 1
      [[ "$n" -eq 100 ]] || break
    done
  done | sort -u
  return "${PIPESTATUS[0]}"
}
declare -A seen=()
for filer in "${filers[@]}"; do
  # portability-ok: jq regex on ubuntu-24.04 runner
  if ! open="$(gh api --paginate "repos/$GITHUB_REPOSITORY/issues?state=open&creator=$filer&per_page=100" \
    --jq '.[] | select(.pull_request == null) | [.number, .created_at, ((.body // "") | sub("^\\s+"; "") | split("\n")[0] | sub("\\s+$"; ""))] | @tsv')"; then
    echo "::warning::could not read $filer's open records: none of them closed"
    continue
  fi
  marker_re='^<!-- (babysit-merge-demotion|post-merge-failure) sha=([0-9a-f]{40}) signal=(schedule|dispatch) -->$'
  while IFS=$'\t' read -r n created first; do
    if [[ ! "$n" =~ ^[1-9][0-9]*$ || -n "${seen[$n]+x}" ||
      ! "$created" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ||
      ! "$first" =~ $marker_re ]]; then
      continue
    fi
    seen[$n]=1
    sha="${BASH_REMATCH[2]}"
    # shellcheck disable=SC2016 # GraphQL variables, not shell ones
    edited="$(gh api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){issue(number:$n){lastEditedAt}}}' \
      -f o="${GITHUB_REPOSITORY%%/*}" -f r="${GITHUB_REPOSITORY#*/}" -F n="$n" \
      --jq '.data.repository.issue | if . == null then "unread" else (.lastEditedAt // "never") end')" || edited=unread
    if [[ "$edited" != never ]]; then
      echo "#$n was edited or could not be read: left open"
      continue
    fi
    cleared=''
    failed=''
    span=0
    # portability-ok: runs on ubuntu-24.04 runner
    from="$(date -u -d "$created" +%s)"
    while [[ -z "$cleared$failed" ]] && ((from <= now)); do
      if ((span == spans)); then
        echo "::warning::more than $spans spans of green runs after #$n: left open"
        failed=1
        break
      fi
      # portability-ok: runs on ubuntu-24.04 runner
      since="$(date -u -d "@$from" +%Y-%m-%dT%H:%M:%SZ)"
      # portability-ok: runs on ubuntu-24.04 runner
      until="$(date -u -d "@$((from + span_s))" +%Y-%m-%dT%H:%M:%SZ)"
      if ! runs="$(green "$since" "$until" "$created")"; then
        echo "::warning::could not list the green runs after #$n: left open"
        failed=1
        break
      fi
      while read -r _ head url; do
        [[ -n "$head" ]] || continue
        if ! ahead="$(gh api "repos/$GITHUB_REPOSITORY/compare/$head...$sha" --jq .status)" ||
          { [[ "$ahead" == behind ]] &&
            ! on_main="$(gh api "repos/$GITHUB_REPOSITORY/compare/$head...$tip" --jq .status)"; }; then
          echo "#$n: a compare did not read: left open"
          failed=1
          break
        fi
        [[ "$ahead" == behind ]] || continue
        if [[ "$on_main" == ahead || "$on_main" == identical ]]; then
          cleared="$head $url"
          break
        fi
      done <<<"$runs"
      span=$((span + 1))
      from=$((from + span_s))
    done
    [[ -z "$failed" ]] || continue
    if [[ -z "$cleared" ]]; then
      echo "#$n: no green full run on main clears it yet"
      continue
    fi
    if gh api -X POST "repos/$GITHUB_REPOSITORY/issues/$n/comments" \
      -f body="Main is green at \`${cleared%% *}\`, a later commit: ${cleared#* }" >/dev/null &&
      gh api -X PATCH "repos/$GITHUB_REPOSITORY/issues/$n" -f state=closed -f state_reason=completed >/dev/null; then
      echo "closed #$n: main is green at ${cleared:0:12}"
    else
      echo "::warning::could not close #$n"
    fi
  done <<<"$open"
done
