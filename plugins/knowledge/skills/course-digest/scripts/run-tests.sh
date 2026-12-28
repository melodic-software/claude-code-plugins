#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${SCRIPT_DIR%/*/*/*}"
exec bash "$PLUGIN_ROOT/scripts/run-extraction-tests.sh" --skill course-digest "$@"
