#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/python-probe.sh
. "$SCRIPT_DIR/lib/python-probe.sh" || exit 2
python_probe::require_repo_python3 check-spoke-heading-cites
exec python3 -I "$SCRIPT_DIR/check-spoke-heading-cites.py" "$@"
