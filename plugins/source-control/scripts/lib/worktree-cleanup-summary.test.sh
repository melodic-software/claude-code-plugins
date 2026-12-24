#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree_cleanup_summary.py
# shellcheck disable=SC2034,SC2154 # the sourced library reads and sets the shared cleanup state
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

FAILED=0
check() {
  if [[ "$2" == "$3" ]]; then
    printf 'PASS: %s\n' "$1"
  else
    printf 'FAIL: %s (expected %s, got %s)\n' "$1" "$2" "$3" >&2
    FAILED=$((FAILED + 1))
  fi
}

manifest_file="$TMP/manifest" run_file="$TMP/run" deleted_branches_log="$TMP/branches"
touch "$manifest_file" "$run_file" "$deleted_branches_log"
unreg_removed=0 surviving_missing_records=0 control_ok=true wsl_status="" dry_run=false
cp "$SCRIPT_DIR/worktree-cleanup-ops.sh" "$TMP/"

# shellcheck source=worktree-cleanup-ops.sh
source "$SCRIPT_DIR/worktree-cleanup-ops.sh"
failed=0
summary_from_manifest >"$TMP/out" 2>&1
check "a summary that prints adds no failure" 0 "$failed"

# shellcheck source=worktree-cleanup-ops.sh
source "$TMP/worktree-cleanup-ops.sh"
summary_from_manifest >"$TMP/out" 2>&1
check "a summary without its program counts as a failure" 1 "$failed"
check "and the user is told that the summary is missing" 1 "$(grep -c 'the summary is missing or partial' "$TMP/out")"

((FAILED == 0))
