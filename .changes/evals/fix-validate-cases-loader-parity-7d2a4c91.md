---
bump: patch
---

### Fixed

- `validate-cases.py` fails a regex grader whose `match` is not `contains`, `not_contains` or `count:N`, such as `match: false`, which `claude plugin eval` refuses to load; it was silent, or only a sample-check warning.
- `validate-cases.py` reads literal (`|`) and folded (`>`) block scalars, with chomping and indentation indicators, instead of failing every file that uses one; the eval loader parses them as YAML.
- `validate-cases.py` no longer fails a `plugins` entry naming a second plugin outside the eval directory, such as a sibling plugin under the containment root; only an entry inside the eval directory, or covering the case, must sit in a subdirectory of the case.
