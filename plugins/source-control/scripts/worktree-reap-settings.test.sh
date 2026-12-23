#!/usr/bin/env bash
# test-scope: plugins/source-control/scripts/worktree-reap.sh plugins/source-control/scripts/lib/worktree-cleanup-ops.sh plugins/source-control/scripts/lib/worktree-recovery-unregistered.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=worktree-reap-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/worktree-reap-test-fixtures.sh"
# shellcheck source=worktree-reap-test-roots.sh
source "$SCRIPT_DIR/worktree-reap-test-roots.sh"

cat >"$CFG/settings.json" <<'EOF'
{"pluginConfigs":{"source-control@melodic-software":{"options":{"worktree_reap_after_hours":100}}}}
EOF
OUT_SETTINGS="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_contains "settings.json pluginConfigs sets reap age to 100h" "$OUT_SETTINGS" "reap age 100 h"
assert_contains "100h threshold skips 72h worktrees as under-age" "$OUT_SETTINGS" "would remove 0 worktrees"

OUT_ENV="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS=24 \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof 2>&1
)"
assert_contains "CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS overrides settings.json" "$OUT_ENV" "reap age 24 h"

OUT_CLI="$(
  GIT_CONFIG_GLOBAL="$GCFG" GIT_CONFIG_NOSYSTEM=1 \
    CLAUDE_CONFIG_DIR="$CFG" HOSTNAME="$HOST_NAME" \
    CLAUDE_PLUGIN_OPTION_WORKTREE_REAP_AFTER_HOURS=24 \
    WORKTREE_REAP_PROC_ROOT="$PROC_OK" WORKTREE_REAP_NOW="$NOW_TS" \
    bash "$REAP" --dry-run --no-log --no-pr-proof --reap-after-hours 12 2>&1
)"
assert_contains "CLI --reap-after-hours overrides env and settings.json" "$OUT_CLI" "reap age 12 h"
rm -f "$CFG/settings.json"

[[ $FAILED -eq 0 ]] || exit 1
