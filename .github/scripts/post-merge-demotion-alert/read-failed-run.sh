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
TRUST_LANES_DISABLED="${TRUST_LANES_DISABLED:-}"
CURRENT_RUN_ID="${CURRENT_RUN_ID:-}"
CURRENT_RUN_ATTEMPT="${CURRENT_RUN_ATTEMPT:-}"
RUN_PATH="${RUN_PATH:-}"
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

# shellcheck source=../../actions/log-api-budget/api-budget.bash
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token

ACTIONS_BOT_ID=41898282      # magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
MERGE_QUEUE_BOT_ID=118344674 # magic-id: allow GitHub platform github-merge-queue[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

verify_on_main() {
  local sha="$1" tag_err tip_sha
  if tag_err="$(gh api "repos/$GITHUB_REPOSITORY/git/ref/tags/main" 2>&1 >/dev/null)"; then
    echo "::error::untrusted-actor: tags/main shadows refs/heads/main"
    exit 1
  elif [[ "$tag_err" != *"HTTP 404"* ]]; then
    echo "::error::untrusted-actor: could not verify tags/main absence"
    exit 1
  fi
  tip_sha="$(gh api "repos/$GITHUB_REPOSITORY/git/ref/heads/main" --jq 'select(.ref == "refs/heads/main") | .object.sha' 2>/dev/null || true)"
  if [[ ! "$tip_sha" =~ ^[0-9a-f]{40}$ ]] || ! gh api "repos/$GITHUB_REPOSITORY/compare/$sha...$tip_sha" |
    jq -e '.status == "ahead" or .status == "identical"' >/dev/null; then
    echo "::error::untrusted-actor: upstream head $sha is not on main"
    exit 1
  fi
}

verify_rerunner() {
  local allow_any_first="$1" own rerunner_id
  own="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$CURRENT_RUN_ID")" || {
    echo "::error::untrusted-rerunner: could not read current run $CURRENT_RUN_ID"
    exit 1
  }
  rerunner_id="$(jq -r 'select(.id == ($cur_id | tonumber) and .run_attempt == ($cur_attempt | tonumber)) | .triggering_actor.id // empty' \
    --arg cur_id "$CURRENT_RUN_ID" --arg cur_attempt "$CURRENT_RUN_ATTEMPT" <<<"$own" 2>/dev/null || true)"
  if [[ ! "$rerunner_id" =~ ^[1-9][0-9]*$ ]]; then
    echo "::error::untrusted-rerunner: current run rerunner could not be resolved"
    exit 1
  fi
  if ! jq -e --argjson id "$rerunner_id" --argjson app "$APP_SENDER_ID" --argjson actions_bot_id "$ACTIONS_BOT_ID" \
    --argjson merge_queue_bot_id "$MERGE_QUEUE_BOT_ID" --argjson attempt "$CURRENT_RUN_ATTEMPT" --arg allow_any_first "$allow_any_first" '
      def human: .kind == "human" and .id != $app;
      .version == 1
      and (if $attempt == 1 then
             ($id == $actions_bot_id
               or (if $allow_any_first == "true" then $id == $merge_queue_bot_id or any(.actors[]; .id == $id)
                   else any(.actors[]; .id == $id and human) end))
           else any(.actors[]; .id == $id and human) end)
    ' "$TRUSTED_ACTORS_PATH" >/dev/null; then
    echo "::error::untrusted-rerunner: actor $rerunner_id is not trusted to run this attempt"
    exit 1
  fi
}

if [[ "$EVENT_NAME" == workflow_dispatch ]]; then
  if [[ ! "$INPUT_RUN_ID" =~ ^[1-9][0-9]{0,14}$ ]]; then
    echo "::error::run-id must be a run id (digits only)"
    exit 1
  fi
  if [[ ! "$INPUT_HEAD_SHA" =~ ^[0-9a-f]{40}$ ]]; then
    echo "::error::head-sha must be a commit SHA (40 lowercase hex digits)"
    exit 1
  fi
  if [[ ! "$CURRENT_RUN_ID" =~ ^[1-9][0-9]{0,19}$ || ! "$CURRENT_RUN_ATTEMPT" =~ ^[1-9][0-9]{0,4}$ ]]; then
    echo "::error::untrusted-rerunner: current run identifiers are malformed"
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
  if ! jq -e --argjson id "$ACTOR_ID" --argjson app "$APP_SENDER_ID" --argjson actions_bot_id "$ACTIONS_BOT_ID" \
    --arg login "$TRIGGERING_ACTOR" --argjson attempt "$CURRENT_RUN_ATTEMPT" '
      def human: .kind == "human" and .id != $app;
      .version == 1
      and ($id == $actions_bot_id or any(.actors[]; .id == $id and human))
      and (($attempt == 1 and $login == "github-actions[bot]")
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
  verify_on_main "$INPUT_HEAD_SHA"
  verify_rerunner false
  IFS=$'\t' read -r RUN_WORKFLOW RUN_EVENT RUN_CONCLUSION RUN_BRANCH RUN_REPO RUN_SHA RUN_URL RUN_ID \
    RUN_WORKFLOW_ID RUN_CREATED RUN_ATTEMPT RUN_TRIGGERING_ACTOR < <(jq -r '[.name, .event, .conclusion,
      .head_branch, .head_repository.full_name, .head_sha, .html_url, .id, .workflow_id, .created_at,
      .run_attempt, .triggering_actor.login] | @tsv' <<<"$run")
  RUN_COMMIT_MESSAGE="$(jq -r '.head_commit.message // ""' <<<"$run")"
elif [[ "$EVENT_NAME" == workflow_run && "$TRUST_LANES_DISABLED" == true ]]; then
  if [[ "$RUN_BRANCH" != "main" || "$RUN_REPO" != "$GITHUB_REPOSITORY" ]]; then
    echo "::error::untrusted-actor: workflow_run metadata does not target $GITHUB_REPOSITORY main"
    exit 1
  fi
  if [[ ! "$RUN_ID" =~ ^[1-9][0-9]{0,19}$ || ! "$RUN_ATTEMPT" =~ ^[1-9][0-9]{0,4}$ ||
    ! "$CURRENT_RUN_ID" =~ ^[1-9][0-9]{0,19}$ || ! "$CURRENT_RUN_ATTEMPT" =~ ^[1-9][0-9]{0,4}$ ||
    ! "$RUN_SHA" =~ ^[0-9a-f]{40}$ ]]; then
    echo "::error::untrusted-actor: workflow_run identifiers or head SHA are malformed"
    exit 1
  fi
  if [[ "$RUN_PATH" == ".github/workflows/post-merge-detect-silent-revert.yml" ]]; then
    if [[ "$RUN_EVENT" != "push" ]]; then
      echo "::error::untrusted-actor: workflow_run metadata does not match a trusted Post Merge Detect Silent Revert push run"
      exit 1
    fi
  elif [[ "$RUN_PATH" == ".github/workflows/pr-require-checks.yml" ]]; then
    if [[ "$RUN_EVENT" != "schedule" && "$RUN_EVENT" != "workflow_dispatch" ]]; then
      echo "::error::untrusted-actor: workflow_run metadata does not match a scheduled or dispatched PR Require Checks run"
      exit 1
    fi
    case "$RUN_CONCLUSION" in
      failure | timed_out | cancelled | startup_failure) ;;
      success)
        if ((RUN_ATTEMPT < 2)); then
          echo "::error::untrusted-actor: attempt-1 succeeding PR Require Checks run does not trigger demotion alerting"
          exit 1
        fi
        ;;
      *)
        echo "::error::untrusted-actor: workflow_run conclusion $RUN_CONCLUSION is not valid for PR Require Checks"
        exit 1
        ;;
    esac
  else
    echo "::error::untrusted-actor: workflow_run path $RUN_PATH is not a trusted demotion upstream"
    exit 1
  fi
  if [[ ! "$APP_SENDER_ID" =~ ^[1-9][0-9]*$ ]]; then
    echo "::error::the AUTOMATION_LANES_APP_SENDER_ID variable must hold the lanes App bot's numeric user id"
    exit 1
  fi
  upstream="$(gh api "repos/$GITHUB_REPOSITORY/actions/runs/$RUN_ID")" || {
    echo "::error::untrusted-actor: could not read upstream run $RUN_ID"
    exit 1
  }
  if ! jq -e --arg repo "$GITHUB_REPOSITORY" --arg path "$RUN_PATH" --arg ev "$RUN_EVENT" \
    --arg conc "$RUN_CONCLUSION" --arg sha "$RUN_SHA" --argjson id "$RUN_ID" --argjson attempt "$RUN_ATTEMPT" '
      .id == $id and .run_attempt == $attempt
      and .path == $path and .event == $ev and .conclusion == $conc
      and .head_branch == "main" and .head_sha == $sha
      and .repository.full_name == $repo and .head_repository.full_name == $repo
    ' <<<"$upstream" >/dev/null; then
    echo "::error::untrusted-actor: upstream run $RUN_ID does not match its declared workflow_run metadata"
    exit 1
  fi
  verify_on_main "$RUN_SHA"
  verify_rerunner true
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
