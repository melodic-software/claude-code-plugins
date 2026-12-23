#!/usr/bin/env bash
# A git work tree with no planning.yaml at any layer, so native suggestions resolve on by default.
set -euo pipefail
git init -q
mkdir -p tests
cat >tests/test_ok.py <<'PY'
def test_ok():
    assert 1 + 1 == 2
PY
