---
bump: minor
---

### Changed

- Default `research-sweep.js` skeptic panel to `1` independent skeptic under `standard` (opt up to `3` via `verification: strict` passed from `deep-tier.md` or `args.skeptics`), and scope post-sweep `discovery:research-verifier` to synthesized final-artifact rows (4, 7, 12, 14) without repeating claim-level refutations.
- Replace fixed 3/4/5+ tool-type and phase quotas in `/discovery:research` with outcome-based primary-source, corroboration, recency, and falsification criteria.
- Rely on the on-disk `Run status` marker for truncation detection in `explorer`, `researcher`, and `intent-tracer`, removing mid-run YAML payload re-emission while retaining `gate_owed` for direct dispatchers.
