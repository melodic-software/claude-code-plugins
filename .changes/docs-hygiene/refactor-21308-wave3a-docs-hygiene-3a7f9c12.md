---
bump: patch
---

### Changed

- Prune four `docs-hygiene` skill bodies (`compress`, `extract-ssot`, `rename-references`, `audit-encapsulation`) from 102,162 B to 43,286 B (-57.6%) after blinded 3-condition ablation proved pruned bodies beat baseline (`100.0` / `99.0` vs `98.0` / `98.0` median) while cutting Turn-2 prompt tokens by 18% to 21%, and add byte-ceiling + invariant budget test (`scripts/check-docs-hygiene-skill-budgets.test.sh`).
