#!/usr/bin/env bash
# test-scope: scripts/fixtures/vendor-gitleaks-rules/* scripts/vendor_gitleaks_rules.py
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=lib/pytest-python.sh
. "$SCRIPT_DIR/lib/pytest-python.sh"
# shellcheck source=lib/python-probe.sh
. "$SCRIPT_DIR/lib/python-probe.sh"

MIN_PY="$(sed -n 's/^MIN_PYTHON = (\([0-9]*\), \([0-9]*\)).*/\1.\2/p' "$SCRIPT_DIR/vendor_gitleaks_rules.py")"
if [[ -z "$MIN_PY" ]]; then
  echo "FAIL: could not parse MIN_PYTHON from $SCRIPT_DIR/vendor_gitleaks_rules.py" >&2
  exit 1
fi

PYTHON="$(
  set +e
  pytest_python::resolve
)"
if ! "$PYTHON" -c "import sys; floor = tuple(int(p) for p in '$MIN_PY'.split('.')); raise SystemExit(0 if sys.version_info >= floor else 1)" 2>/dev/null; then
  python_probe::require_to PYTHON "$SCRIPT_DIR/vendor_gitleaks_rules.py"
fi

if ! "$PYTHON" -c 'import pytest' 2>/dev/null; then
  echo "SKIP: pytest not installed for $PYTHON"
  exit 0
fi

exec "$PYTHON" -m pytest "$SCRIPT_DIR/test_vendor_gitleaks_rules.py" -q -p no:cacheprovider
