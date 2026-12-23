#!/usr/bin/env bash
# A git work tree with no convention-home pointer, so the plugin reads docs/conventions/planning.yaml.
set -euo pipefail
git init -q
mkdir -p tests
cat >tests/test_ok.py <<'PY'
def test_ok():
    assert 1 + 1 == 2
PY
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/planning.yaml
