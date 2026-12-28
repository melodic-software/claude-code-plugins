---
bump: patch
---

### Changed

- Raise `stage-normalizer` `maxTurns` from `10` to `40`.
- Switch `brief-reviewer` and `doc-drift-detector` to the session's model and effort. `/review:fanout run-everything` passes both on every tier-2 leaf (always `opus`, at the `verifier.fanout` effort or `high`), returns the pair as `roles.tier2`, and shows it in `## Surfaces`. Its default mode passes `model: opus` and `effort: high` on every slice. `/review:merge-risk` passes `effort: high`, and `model: opus` when the session runs on a weaker model.
