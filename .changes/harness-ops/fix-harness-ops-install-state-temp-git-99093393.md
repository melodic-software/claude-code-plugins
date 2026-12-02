---
bump: patch
---

### Fixed

- `audit-install-state` reports the `plugins/cache/temp_git_*` staging clones that failed or abandoned plugin fetches leave behind. A new `temp_git_clones` block gives their total, bytes and the 25 largest, each with its file count, newest mtime, the creation time embedded in its name and whether it carries an `.orphaned_at` marker (by stat; the marker is never read). Its reading is `unclassified-report-only` with `no-upstream-row`, never a deletion list. Before, these directories were excluded from `unreferenced_versions` but reported nowhere, so an install holding dozens of them showed none. The report schema is now `claude-install-state/5`.
