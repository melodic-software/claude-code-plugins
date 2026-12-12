---
bump: patch
---

### Changed

- Prune three `harness-config` skill bodies (`audit-instructions`, `audit-pass`, `audit-prompting-postures`) from 94,496 B to 48,277 B (-48.9%) after blinded 3-condition ablation proved pruned bodies beat or tied baseline (`98.0` / `100.0` vs `98.0` / `98.0` median) while cutting Turn-2 prompt tokens by 14% to 19%, and add byte-ceiling + invariant budget test (`scripts/check-harness-config-skill-budgets.test.sh`).
