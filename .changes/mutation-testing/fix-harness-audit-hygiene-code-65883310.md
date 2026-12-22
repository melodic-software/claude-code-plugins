---
bump: patch
---

### Added

- `scripts/findings-destination.sh` proves that git ignores a findings file before anything writes it: it finds the checkouts that govern the memory root, refuses a root holding tracked files or source, writes the self-ignore guard, and picks a free file name.

### Changed

- `--persist-findings` steps now name the sections of the bundled producer contract to read, so a run reads about 7 KB of it instead of the whole 157 KB file.
