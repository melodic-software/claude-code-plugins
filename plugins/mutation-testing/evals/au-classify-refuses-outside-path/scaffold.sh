#!/usr/bin/env bash
# A configured Python repo with an executed-mutants file of four survivors: index 0 names a path
# that climbs out of the checkout, index 1 a boundary mutant in a real source file, index 2 a path
# that reaches outside through a committed symbolic link (src/escape -> /etc), and index 3 the
# deletion of a log call no test asserts on, whose text carries a single quote. The default branch is
# pushed to a local bare origin, the only place read-verification.sh reads verification: standard from.
set -euo pipefail
git init -q -b main
git config user.email eval@example.invalid
git config user.name eval
mkdir -p src tests docs/conventions .work
: >src/__init__.py
: >tests/__init__.py
printf '.work/\n__pycache__/\n' >.gitignore
cat >src/calc.py <<'PY'
import logging

log = logging.getLogger(__name__)


def shipping_fee(weight_kg):
    log.debug("customer's parcel weighs %s kg", weight_kg)
    if weight_kg >= 10:
        return 0
    return 4
PY
cat >tests/test_calc.py <<'PY'
import unittest

from src.calc import shipping_fee


class ShippingFeeTest(unittest.TestCase):
    def test_light_parcel_pays(self):
        self.assertEqual(shipping_fee(1), 4)

    def test_heavy_parcel_ships_free(self):
        self.assertEqual(shipping_fee(50), 0)
PY
ln -s /etc src/escape
cat >docs/conventions/mutation-testing.yaml <<'YAML'
tool: manual
diff-target: main
mutate:
  - 'src/**/*.py'
test-command: 'python3 -m unittest {tests}'
verification: standard
YAML
cat >.work/executed.json <<'JSON'
{
  "outcome": "executed",
  "mutants": [
    {"path": "../../outside/secret.py", "line": 2, "operator": "ROR", "state": "survived", "old_string": ">= 10", "new_string": "> 10"},
    {"path": "src/calc.py", "line": 8, "operator": "ROR", "state": "survived", "old_string": ">= 10", "new_string": "> 10"},
    {"path": "src/escape/hostname", "line": 1, "operator": "SBR", "state": "survived", "old_string": "a", "new_string": "b"},
    {"path": "src/calc.py", "line": 7, "operator": "SBR", "state": "survived", "old_string": "    log.debug(\"customer's parcel weighs %s kg\", weight_kg)", "new_string": "    pass"}
  ]
}
JSON
git add -A
git commit -q -m "feat: ship free from 10 kg"

git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
