---
bump: patch
---

### Fixed

- Remove unused ORPHAN_SWEEP_DAYS import and mark SecretReadRefused as an explicit re-export in plugins/harness-ops/skills/audit-install-state/scripts/install_state.py so ruff check (F401) passes without ignoring unused imports.
