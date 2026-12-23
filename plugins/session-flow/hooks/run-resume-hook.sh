#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_RESUME_CONTEXT_ENABLED:-}" != false ]] || exit 0

HOOKS_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOKS_DIR" != "${BASH_SOURCE[0]}" ]] || HOOKS_DIR=.
PLUGIN_ROOT="$HOOKS_DIR/.."

# shellcheck source=../lib/python-probe.sh
source "$PLUGIN_ROOT/lib/python-probe.sh" 2>/dev/null || exit 0
python_probe::run_hook "$PLUGIN_ROOT/scripts/resume_hook.py" UserPromptSubmit
exit 0
