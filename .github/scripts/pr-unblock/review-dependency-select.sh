#!/usr/bin/env bash
# shellcheck disable=SC2154,SC2292 # the step body verbatim; the step env sets DEPENDENCY_DIR, PIN_PATCH_FILE, RELOCK_DIR, CDN_SYNC_DIR and RESOLVED, and the runner GITHUB_OUTPUT
set -e
mkdir -p "$DEPENDENCY_DIR" "$(dirname "$PIN_PATCH_FILE")" "$RELOCK_DIR" "$CDN_SYNC_DIR"
DEPENDENCY_REVIEW_ROUNDS=$(jq -r '.loop["dependency-review-rounds"] // empty' "$RESOLVED")
export DEPENDENCY_REVIEW_ROUNDS
DEPENDENCY_FILE="$DEPENDENCY_DIR/dependency.json" CONTEXT_RUN_FILE="$DEPENDENCY_DIR/context.json" \
  node .base/.github/scripts/pr-unblock/review-dependency.mjs select
if [ -f "$RELOCK_DIR/request.json" ]; then
  cp .base/.github/scripts/pr-unblock/relock-requirements.sh .base/.github/requirements-relock.txt "$RELOCK_DIR/"
fi
if [ -f "$DEPENDENCY_DIR/dependency.json" ]; then
  sum=$(sha256sum <"$DEPENDENCY_DIR/dependency.json")
  echo "context-sha256=${sum%% *}" >>"$GITHUB_OUTPUT"
  sum=$(sha256sum <"$DEPENDENCY_DIR/context.json")
  echo "run-sha256=${sum%% *}" >>"$GITHUB_OUTPUT"
fi
