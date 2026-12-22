---
bump: patch
---

### Changed

- Lower `agents/placement-reviewer.md` frontmatter effort pin from `high` to `medium` on measured `claude-opus-5-6` (`2.1.354`) win (`10/12` vs `9/12`, score `0.967` vs `0.908`, `0/6` vs `1/6` decline-guard false-accept), and document in `skills/realign/context/agent-review.md` that callers running on `claude-opus-5-5` should pass per-call `effort: high` (Refs: #21381).
- Update effort calibration stamps in `scripts/verify-load.sh`, `skills/migrate/scripts/cutover-check.sh`, `skills/migrate/scripts/remove-shims.sh`, `skills/migrate/reference/sources.md`, and `evals/adherence-experiment.sh` to Claude 5.6 (`2.1.354`; Refs: #21381).
