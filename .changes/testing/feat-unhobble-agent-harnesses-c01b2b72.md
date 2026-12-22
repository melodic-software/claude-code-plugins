---
bump: patch
---

### Changed

- Removed the per-round LLM `green-verifier` phase from `fix-until-green.js` in favor of deterministic git/scope checks plus a single final verification, raised agent `maxTurns` backstops to 80, and added deterministic wall-clock pacing context.
