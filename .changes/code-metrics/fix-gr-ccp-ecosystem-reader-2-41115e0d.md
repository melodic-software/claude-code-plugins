---
bump: patch
---

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.
- `resolve-config.py --help` describes each option.

### Fixed

- An audit and `/code-metrics:setup check` read the same organization records. Before, an audit still applied the records that setup reported as unreadable because one of them had no `globs`.
