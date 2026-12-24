#!/usr/bin/env bash
# A configured Python repo with an empty team arid record and one personal entry.
set -euo pipefail
fixtures="$(cd "$(dirname "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
bash "${fixtures}/seed-shipping.sh" configured
cat >src/calc.py <<'PY'
import logging

log = logging.getLogger(__name__)


def shipping_fee(weight_kg):
    log.debug("fee for %s kg", weight_kg)
    if weight_kg >= 10:
        return 0
    return 4
PY
git commit -q -am "feat: log the weight a fee is asked for"
mkdir -p .claude
cat >.claude/mutation-testing-arid.md <<'MD'
# Arid-node suppressions

```yaml
suppressions: {}
```
MD
printf '*.local.md\n' >>.gitignore
git add -A
git commit -q -m "chore: mutation-testing records"
cat >.claude/mutation-testing-arid.local.md <<'MD'
# Personal arid-node suppressions

```yaml
suppressions:
  f317dbb98328eeec:
    check: mutation-testing/operator/SBR
    claim: arid(kind=log-call)
    sites:
      - surface: src/calc.py
        anchor/v1: "e:6977ca770121:597ed363"
    reason: "Logging call; the suite asserts on no log output."
    date: 2026-10-01
```
MD
