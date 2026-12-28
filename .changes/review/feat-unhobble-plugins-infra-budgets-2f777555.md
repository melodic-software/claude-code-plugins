---
bump: patch
---

### Changed

- Raise `stage-normalizer` `maxTurns` from `10` to `40`.
- Switch `brief-reviewer` and `doc-drift-detector` to the session's model and effort. `/review:fanout` passes both on every tier-2 leaf (the `verifier.fanout` route, else `opus` at `high`), returns the pair as `roles.tier2`, and shows it in `## Surfaces`. `/review:merge-risk` passes `effort: high`, and `model: opus` when the session runs on a weaker model.
