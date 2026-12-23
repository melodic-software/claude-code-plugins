---
bump: patch
---

### Fixed

- **`handoff`**: a pause commit (`wip_commit: true`) stages, checks and commits in three separate calls. When a changed file does not stage, it commits nothing, does not stage the file with `git add --sparse` or `--force`, and gives you the command instead, with the path in single quotes. When the path holds a quote or a control character, it names the path and gives no command.
- **`go-with-recommendations`**: calls the evidence check even when that skill is not in the session's skill list.
