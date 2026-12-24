#!/usr/bin/env bash
set -euo pipefail

BASE_DIR="${BASE_DIR:?BASE_DIR is required}"
TARGET_DIR="${TARGET_DIR:?TARGET_DIR is required}"
DEFAULT_BRANCH="${DEFAULT_BRANCH:?DEFAULT_BRANCH is required}"

check_mjs="$BASE_DIR/plugins/formal-verification/scripts/check.mjs"
if [[ -f "$BASE_DIR/scripts/ensure-assembled-plugins.sh" ]] &&
  bash "$BASE_DIR/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
  check_mjs="$(bash "$BASE_DIR/scripts/ensure-assembled-plugins.sh" --resolve plugins/formal-verification/scripts/check.mjs)"
fi
exec node "$check_mjs" \
  --project-dir "$TARGET_DIR" \
  --skills-dir scripts/skills \
  --default-ref "refs/remotes/origin/$DEFAULT_BRANCH"
