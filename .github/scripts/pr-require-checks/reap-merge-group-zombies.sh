#!/usr/bin/env bash
set -euo pipefail

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

# shellcheck source=/dev/null
if ! declare -F api_budget_emit >/dev/null && [[ -s "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" ]]; then
  . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" && api_budget_wrap_gh github-token
  trap 'api_budget_emit_stops; api_budget_emit github-token; api_budget_emit_calls github-token; api_budget_emit_content; api_budget_emit_routes github-token; rm -rf "$tmpdir"' EXIT
fi

GITHUB_REPOSITORY="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
BASE_BRANCH="${BASE_BRANCH:-main}"
BASE_BRANCH="${BASE_BRANCH#refs/heads/}"
TARGET_WORKFLOW="${TARGET_WORKFLOW:-pr-require-checks.yml}"
CURRENT_HEAD_SHA="${CURRENT_HEAD_SHA:-}"
MIN_AGE_SECONDS="${MIN_AGE_SECONDS:-20}"
NOW_EPOCH="${NOW_EPOCH:-$(date +%s)}"

if [[ "$GITHUB_REPOSITORY" != */* ]]; then
  echo "::notice::reap-merge-group-zombies: invalid GITHUB_REPOSITORY '$GITHUB_REPOSITORY'; skipping."
  exit 0
fi
if [[ ! "$MIN_AGE_SECONDS" =~ ^[0-9]+$ || ! "$NOW_EPOCH" =~ ^[0-9]+$ ]]; then
  echo "::notice::reap-merge-group-zombies: invalid MIN_AGE_SECONDS/NOW_EPOCH; skipping."
  exit 0
fi

OWNER="${GITHUB_REPOSITORY%%/*}"
REPO="${GITHUB_REPOSITORY#*/}"

# shellcheck disable=SC2016 # GraphQL variables, not shell expansion
queue_query='query($owner: String!, $name: String!, $branch: String!) {
  repository(owner: $owner, name: $name) {
    mergeQueue(branch: $branch) {
      entries(first: 100) {
        nodes {
          headCommit { oid }
        }
      }
    }
  }
}'

if ! queue_json="$(gh api graphql -f "query=$queue_query" -f "owner=$OWNER" -f "name=$REPO" -f "branch=$BASE_BRANCH")"; then
  echo "::notice::reap-merge-group-zombies: could not read mergeQueue for $BASE_BRANCH; skipping."
  exit 0
fi

active_json="$(jq -c --arg cur "$CURRENT_HEAD_SHA" '
  [
    (.data.repository.mergeQueue.entries.nodes // [] | .[] | .headCommit.oid // empty),
    (if $cur != "" then $cur else empty end)
  ] | unique
' <<<"$queue_json")"

if [[ "$active_json" == "[]" ]]; then
  echo "reap-merge-group-zombies: no active mergeQueue commits for $BASE_BRANCH; nothing to reap."
  exit 0
fi

runs_jsonl="$tmpdir/runs.jsonl"
page_file="$tmpdir/page.json"
: >"$runs_jsonl"
for st in queued in_progress waiting pending; do
  if ! gh api --paginate "repos/$GITHUB_REPOSITORY/actions/workflows/$TARGET_WORKFLOW/runs?event=merge_group&status=$st&per_page=100" >"$page_file"; then
    echo "::notice::reap-merge-group-zombies: could not list $st merge_group runs for $TARGET_WORKFLOW; skipping."
    exit 0
  fi
  jq -c '.workflow_runs // [] | .[] | {id, status, head_branch, head_sha, created_at}' "$page_file" >>"$runs_jsonl"
done

cutoff_epoch=$((NOW_EPOCH - MIN_AGE_SECONDS))
mapfile -t zombies < <(
  jq -rs --arg base "$BASE_BRANCH" --argjson active "$active_json" --argjson cutoff "$cutoff_epoch" '
    unique_by(.id)[]
    | select(.status == "queued" or .status == "in_progress" or .status == "waiting" or .status == "pending")
    | select((.head_branch // "") | startswith("gh-readonly-queue/" + $base + "/"))
    | select((.head_sha // "") as $sha | ($active | index($sha)) == null)
    | select(((.created_at // "") | try fromdateiso8601 catch ($cutoff + 1)) <= $cutoff)
    | "\(.id)\t\(.head_sha)\t\(.status)"
  ' <"$runs_jsonl"
)

if ((${#zombies[@]} == 0)); then
  echo "Reaped 0 superseded merge_group run(s) for $TARGET_WORKFLOW."
  exit 0
fi

reaped=0
for row in "${zombies[@]}"; do
  IFS=$'\t' read -r run_id run_sha run_status <<<"$row"
  [[ "$run_id" =~ ^[0-9]+$ ]] || continue
  if gh api --method POST "repos/$GITHUB_REPOSITORY/actions/runs/$run_id/cancel" >/dev/null 2>&1; then
    echo "Cancelled superseded merge_group run $run_id ($run_status, sha=${run_sha:0:10})."
    reaped=$((reaped + 1))
  else
    echo "Skipped merge_group run $run_id (already completed or could not cancel)."
  fi
done

echo "Reaped $reaped superseded merge_group run(s) for $TARGET_WORKFLOW."
