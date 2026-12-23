#!/usr/bin/env bash
set -uo pipefail

EVENT="${1:-}"
[[ -n "$EVENT" ]] || exit 0
DATA="${CLAUDE_PLUGIN_DATA:-}"
case "${DATA##*/}" in
  session-flow | session-flow-*) [[ -d "$DATA/away" ]] || exit 0 ;;
  *) ;;
esac

HOOKS_DIR="${BASH_SOURCE[0]%/*}"
[[ "$HOOKS_DIR" != "${BASH_SOURCE[0]}" ]] || HOOKS_DIR=.
PLUGIN_ROOT="$HOOKS_DIR/.."

# shellcheck source=../lib/python-probe.sh
source "$PLUGIN_ROOT/lib/python-probe.sh" 2>/dev/null || exit 0
python_probe::run_hook "$PLUGIN_ROOT/scripts/away.py" "$EVENT"
exit 0
