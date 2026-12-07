#!/usr/bin/env bash
# shellcheck disable=SC1091,SC2310 # main's checkout holds api-budget.bash; wrapped gh intentionally runs in || guard
set -euo pipefail

EVENT_NAME="${EVENT_NAME:-}"
INPUT_RUN_ID="${INPUT_RUN_ID:-}"
INPUT_HEAD_SHA="${INPUT_HEAD_SHA:-}"
ACTOR_ID="${ACTOR_ID:-}"
TRIGGERING_ACTOR="${TRIGGERING_ACTOR:-}"
APP_SENDER_ID="${APP_SENDER_ID:-}"
TRUSTED_ACTORS_PATH="${TRUSTED_ACTORS_PATH:-}"
RUN_WORKFLOW="${RUN_WORKFLOW:-}"
RUN_EVENT="${RUN_EVENT:-}"
RUN_CONCLUSION="${RUN_CONCLUSION:-}"
RUN_BRANCH="${RUN_BRANCH:-}"
RUN_REPO="${RUN_REPO:-}"
RUN_SHA="${RUN_SHA:-}"
RUN_URL="${RUN_URL:-}"
RUN_ID="${RUN_ID:-}"
RUN_WORKFLOW_ID="${RUN_WORKFLOW_ID:-}"
RUN_CREATED="${RUN_CREATED:-}"
RUN_ATTEMPT="${RUN_ATTEMPT:-}"
RUN_TRIGGERING_ACTOR="${RUN_TRIGGERING_ACTOR:-}"
RUN_COMMIT_MESSAGE="${RUN_COMMIT_MESSAGE:-}"
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../../.github/actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

if [[ "$EVENT_NAME" == workflow_dispatch ]]; then
  if [[ ! "$INPUT_RUN_ID" =~ ^[1-9][0-9]{0,14}$ ]]; then
    echo "::error::run-id must be a run id (digits only)"
    exit 1
  fi
  if [[ ! "$INPUT_HEAD_SHA" =~ ^[0-9a-f]{40}$ ]]; then
    echo "::error::head-sha must be a commit SHA (40 lowercase hex digits)"
    exit 1
  fi
  if [[ ! "$APP_SENDER_ID" =~ ^[1-9][0-9]*$ ]]; then
    echo "::error::the AUTOMATION_LANES_APP_SENDER_ID variable must hold the lanes App bot's numeric user id"
    exit 1
  fi
  if [[ ! "$ACTOR_ID" =~ ^[1-9][0-9]*$ || "$ACTOR_ID" == "$APP_SENDER_ID" ]]; then
    echo "::error::untrusted-actor: the lanes App cannot send a run here"
    exit 1
  fi
  ACTIONS_BOT_ID=41898282 # magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
  if ! jq -e --argjson id "$ACTOR_ID" --argjson app "$APP_SENDER_ID" --argjson actions_bot_id "$ACTIONS_BOT_ID" --arg login "$TRIGGERING_ACTOR" '
      def human: .kind == "human" and .id != $app;
      .version == 1
      and ($id == $actions_bot_id or any(.actors[]; .id == $id and human))
      and ($login == "github-actions[bot]"
        or any(.actors[]; (.login | ascii_downcase) == ($login | ascii_downcase) and human))
    ' "$TRUSTED_ACTORS_PATH" >/dev/null; then
    echo "::error::untrusted-actor: the sender or re-runner is neither github-actions[bot] nor a listed human"
    exit 1
  fi
  run="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$INPUT_RUN_ID/attempts/1")" || {
    echo "::error::could not read attempt 1 of run $INPUT_RUN_ID"
    exit 1
  }
  if ! jq -e --arg repo "$GITHUB_REPOSITORY" --argjson id "$INPUT_RUN_ID" '
      .id == $id and .run_attempt == 1
      and .path == ".github/workflows/pr-require-checks.yml"
      and .event == "workflow_dispatch" and .actor.login == "github-actions[bot]"
      and .head_branch == "main"
      and .repository.full_name == $repo and .head_repository.full_name == $repo
      and .status == "completed"
      and (.conclusion | IN("failure", "timed_out", "cancelled", "startup_failure", "action_required"))
    ' <<<"$run" >/dev/null; then
    echo "::error::run $INPUT_RUN_ID is not a red pr-require-checks.yml run on main of $GITHUB_REPOSITORY that github-actions[bot] dispatched"
    exit 1
  fi
  if ! jq -e --arg sha "$INPUT_HEAD_SHA" '.head_sha == $sha' <<<"$run" >/dev/null; then
    echo "::error::head-sha $INPUT_HEAD_SHA is not the head SHA of run $INPUT_RUN_ID"
    exit 1
  fi
  IFS=$'\t' read -r RUN_WORKFLOW RUN_EVENT RUN_CONCLUSION RUN_BRANCH RUN_REPO RUN_SHA RUN_URL RUN_ID \
    RUN_WORKFLOW_ID RUN_CREATED RUN_ATTEMPT RUN_TRIGGERING_ACTOR < <(jq -r '[.name, .event, .conclusion,
      .head_branch, .head_repository.full_name, .head_sha, .html_url, .id, .workflow_id, .created_at,
      .run_attempt, .triggering_actor.login] | @tsv' <<<"$run")
  RUN_COMMIT_MESSAGE="$(jq -r '.head_commit.message // ""' <<<"$run")"
fi
delimiter="EOF_$(openssl rand -hex 16)"
{
  echo "name=$RUN_WORKFLOW"
  echo "event=$RUN_EVENT"
  echo "conclusion=$RUN_CONCLUSION"
  echo "branch=$RUN_BRANCH"
  echo "repo=$RUN_REPO"
  echo "sha=$RUN_SHA"
  echo "url=$RUN_URL"
  echo "id=$RUN_ID"
  echo "workflow-id=$RUN_WORKFLOW_ID"
  echo "created=$RUN_CREATED"
  echo "attempt=$RUN_ATTEMPT"
  echo "triggering-actor=$RUN_TRIGGERING_ACTOR"
  echo "commit-message<<$delimiter"
  echo "$RUN_COMMIT_MESSAGE"
  echo "$delimiter"
} >>"$GITHUB_OUTPUT"
