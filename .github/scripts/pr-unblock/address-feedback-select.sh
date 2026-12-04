#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2292 # the step body verbatim; the step env sets FEEDBACK_DIR and RESOLVED, and the runner GITHUB_OUTPUT
set -e
mkdir -p "$FEEDBACK_DIR"
REVIEW_ROUNDS=$(jq -r '.loop["review-rounds"]' "$RESOLVED")
export REVIEW_ROUNDS
REVIEWER_IDS=$(jq -r '.["review-threads"]["reviewer-ids"] // [] | .[]' "$RESOLVED")
export REVIEWER_IDS
LANE_IDENTITY=$(yq '.merge."agent-identity" // ""' .base/docs/conventions/pr-pipeline.yaml)
export LANE_IDENTITY
BODY_REFRESH=true BODY_SECTIONS=""
if [ -f .base/docs/conventions/source-control.yaml ]; then
  BODY_REFRESH=$(yq '.pr_body_refresh' .base/docs/conventions/source-control.yaml)
  BODY_SECTIONS=$(yq '.pr_body_required_sections | select(tag == "!!seq") | .[]' .base/docs/conventions/source-control.yaml)
fi
export BODY_REFRESH BODY_SECTIONS
THREAD_FILE="$FEEDBACK_DIR/threads.json" RUN_FILE="$FEEDBACK_DIR/run.json" \
  node .base/.github/scripts/pr-unblock/address-feedback.mjs select
if [ -f "$FEEDBACK_DIR/threads.json" ]; then
  for name in threads run; do
    sum=$(sha256sum <"$FEEDBACK_DIR/$name.json")
    echo "$name-sha256=${sum%% *}" >>"$GITHUB_OUTPUT"
  done
fi
