#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree_cleanup_summary.py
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

touch "$TMP/manifest" "$TMP/run" "$TMP/branches"
cp "$SCRIPT_DIR/worktree-cleanup-ops.sh" "$TMP/"

summary() {
  manifest_file="$TMP/manifest" run_file="$TMP/run" deleted_branches_log="$TMP/branches" \
    unreg_removed=0 surviving_missing_records=0 control_ok=true wsl_status="" dry_run=false failed=0 \
    bash -c 'source "$1" && summary_from_manifest && echo "failed=$failed"' _ "$1" 2>&1
}

check "a summary that prints adds no failure" "failed=0" "$(summary "$SCRIPT_DIR/worktree-cleanup-ops.sh" | tail -n 1)"
without="$(summary "$TMP/worktree-cleanup-ops.sh")"
check "a summary without its program counts as a failure" "failed=1" "$(tail -n 1 <<<"$without")"
check "and the user is told that the summary is missing" 1 "$(grep -c 'the summary is missing or partial' <<<"$without")"

((FAILED == 0))
