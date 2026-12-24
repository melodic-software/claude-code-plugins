#!/usr/bin/env bash
WRAPPER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/worktree-plugin.sh
. "$WRAPPER_DIR/lib/worktree-plugin.sh" || exit 2
export WORKTREE_REAP_EXTENSION="$WRAPPER_DIR/worktree-reap-plugin-records.sh"
# shellcheck source=worktree-reap-engine.sh
. "$WRAPPER_DIR/worktree-reap-engine.sh"
