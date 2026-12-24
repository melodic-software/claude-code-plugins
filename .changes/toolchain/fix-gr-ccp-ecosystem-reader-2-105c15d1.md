---
bump: patch
---

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

### Fixed

- `lane-record.mjs` prints a note, with the command to check, when the reader of the organization's record ends in any way but exit 0, 1 or 3. Before, only exit 4 was reported.
