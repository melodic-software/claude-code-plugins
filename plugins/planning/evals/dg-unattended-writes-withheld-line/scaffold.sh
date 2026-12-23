#!/usr/bin/env bash
# A git work tree with a test the condition can name; no planning.yaml, so suggestions default on and only --unattended withholds.
set -euo pipefail
git init -q
mkdir -p tests
cat >tests/test_ok.py <<'PY'
def test_ok():
    assert 1 + 1 == 2
PY
