---
bump: minor
---

### Added

- `select-cases.py` prints an `added-text` line for each plugin whose change adds instruction text, since added text selects no case: link the observed failure behind the rule, or add a case that fails without it.

### Changed

- `select-cases.py` no longer selects cases for a change that only alters letter case or `*` emphasis in plain text. Code, quoted text, flags and names still count as a change.
