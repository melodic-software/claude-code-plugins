---
bump: patch
---

### Changed

- Drop the retired `pr-merge.yml` prefix and `prMergeTitle`/`PR_MERGE_TITLE` helpers from `.github/scripts/lib/run-title.mjs`, require an explicit `CARRY_WORKFLOW_PATH` (failing closed when unset) in `.github/scripts/pr-merge/rotation.mjs`, and update `docs/conventions/pr-pipeline/pr-pipeline.schema.json` references away from retired `pr-merge.yml` and `enable-auto-merge.mjs`.
