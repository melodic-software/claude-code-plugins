---
bump: patch
---

### Changed

- Decomposed `skills/clean/scripts/hygiene.py` into focused vertical-slice modules under `skills/clean/scripts/hygiene_lib/` while keeping `hygiene.py` as a thin CLI entrypoint and re-export facade with unchanged flags, JSON schemas, exit codes, and safety gates.
