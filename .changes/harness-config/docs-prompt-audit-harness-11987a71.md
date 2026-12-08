---
bump: patch
---

### Fixed

- `setup` and `audit` now describe the plugin's tool needs and its read paths as they are: missing curl also stops the docs fetcher, hook coverage is read from the engine's inventory state, and a run with undecided rows is no longer reported as clean.
- Audit skills now match the enforcement ladder's order, the check-placement and verification-level rules, the convention-home exit codes, the postures lane's interface and the `/doctor prompt-audit` gate; they also drop incident links and a grep instruction that broke the read-only plugin-file rule.
