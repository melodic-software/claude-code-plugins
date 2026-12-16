---
bump: none
---

- Fix remaining Windows assertions in `plugins/disk-hygiene/skills/clean/scripts/test_hygiene.py` (`EngineGrammarTests` drive-rooted authority, `EngineInputConfinementTests` platform blocker, `EngineOwnedStateTests` Linux-only apply skip, and `HygieneFacadeDecompositionTests` temp-dir resolution) so the full `Test Windows Secrets` suite passes.
