#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
exec python3 -I "$SCRIPT_DIR/check-spoke-heading-cites.py" "$@"
