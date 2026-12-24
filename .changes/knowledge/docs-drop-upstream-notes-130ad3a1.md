---
bump: major
---

### Removed

- **BREAKING: the `absorb-upstream` skill is gone**, with its `private_record_root` option and the `upstream_records_dir` key of `knowledge.yaml`. Link the outside source where you use it, and keep only your own decision. The schema now refuses `upstream_records_dir`, so delete that line from a repository's `knowledge.yaml`. Records that the skill wrote stay as they are.
- `scripts/repo-visibility.mjs` no longer takes `--repo` or `--commit`; only that skill used them.

### Changed

- `/knowledge:setup check` no longer reports a record directory.
