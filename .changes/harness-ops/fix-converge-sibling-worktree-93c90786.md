---
bump: patch
---

### Fixed

- default converge to an uninstall that keeps the committed entry when a sibling worktree holds the id

  From a main checkout, `claude plugin update <id> -s project` can update
  a linked worktree's record of the same id, and then report "already at
  the latest version" on every later run, so converge's update default
  never brought the row current. When a linked worktree holds a record of
  the id, user scope holds the highest version, and the tracked
  .claude/settings.json holds the entry, converge-plan.sh now defaults to
  `uninstall --keep-data` and restores a clean settings file from HEAD
  afterwards. Update remains the alternative, with a warning. Every
  committed-enable uninstall now gets the same restore.
