---
bump: minor
---

### Added

- Add opt-in `--sort-by activity` and `--top-active <N>` multi-repo targeting helper (`target-scope-activity.mjs`) with 30-day non-merge commit ranking on `origin/HEAD` and shallow-clone fallback, synced in `reference/target-scope.md`.
- Add optional org-agnostic `shared_owners` and `topology_boundaries.do_not_merge` configuration to `improvement.schema.json`, `reference/config.md`, and `/improvement:setup`.
- Add conditional 2+-repo "Cross-repo reuse & topology" synthesis rubric (`skills/find/context/cross-repo-topology.md`) with 7 fail-closed visibility and trust-boundary veto gates.
