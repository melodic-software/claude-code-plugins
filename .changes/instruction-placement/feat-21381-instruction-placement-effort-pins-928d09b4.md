---
bump: minor
---

### Changed

- Pin `effort: high` in `placement-reviewer` agent frontmatter (measured on `claude-opus-5-5` / `2.1.353`: 9/12 vs 5/12 pass rate at `medium`).
- Default `--effort` to `low` when unset (and `CLAUDE_CODE_EFFORT_LEVEL` is unset) in `verify-load.sh`, `remove-shims.sh`, and `cutover-check.sh`, preserving explicit `--effort` and environment overrides.
