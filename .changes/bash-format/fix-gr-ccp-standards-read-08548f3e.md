---
bump: patch
---

### Changed

- The tool configuration of the standards repository is read from origin's default branch in its clone, not from the files checked out there, also when `STANDARDS_DIR` names that clone. An unmerged branch or an uncommitted edit no longer changes what the check reports. A `STANDARDS_DIR` with no such branch, as CI downloads it, is still read as it is.

### Fixed

- When that clone holds the file but not on its default branch, or lacks the merged file, or Git cannot read the clone, or no copy of it can be written, one line says that the check ran without the organization configuration and gives the fix. Before, the tool's own defaults applied without a word or the unmerged file was used.
