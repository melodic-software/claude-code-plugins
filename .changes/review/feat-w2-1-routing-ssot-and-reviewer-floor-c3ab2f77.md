---
bump: minor
---

### Changed

- `skills/council/adapters/claude.yaml` drops `haiku` from `models` (keeping Agent-tool dispatch aliases `opus`, `sonnet`, `fable` and excluding launch-only `best`) and classifies `frontier: [best, fable]`.
- `workflows/fanout-sweep.js` no longer accepts `haiku` in `MODELS`.
- `agents/ecosystem-specialist.md` now runs on `model: opus` at `effort: high` per the `verifier >= worker` rule in `capability-tiers.md`.
