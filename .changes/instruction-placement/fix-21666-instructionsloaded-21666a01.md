---
bump: patch
---

### Fixed

- `migrate`, `check`, `setup`: replace unconditional claims that directly read `AGENTS.md` never fires `InstructionsLoaded` with live pointers to `hooks#instructionsloaded`, keeping the version-independent token canary and Condition F's hook-dependency scan until a live `verify-load.sh` rerun confirms direct reads (#21666).
