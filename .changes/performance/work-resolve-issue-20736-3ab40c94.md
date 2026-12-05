---
bump: minor
---

### Added

- `findings.py` `status-timing`, `pr-timing`, `permission-counts` and `lint-catalog` take `--repo <dir>`: git and gh run in that directory and a relative path argument resolves under it, so a run from outside the repository prints what a run from inside it prints. A `--repo` that is not a directory exits 2. `ci-timing`'s `--repo` stays the GitHub `OWNER/REPO`.
- `untracked-cache-probe.sh` takes `--repo <dir>` and `--json`, which prints one JSON object of the same result fields.

### Fixed

- `untracked-cache-probe.sh` no longer reports `not-checked` when you leave out `--scratch-root` and the system temp directory sits on another volume than the repository, such as a tmpfs `/tmp` on Linux or WSL. It creates its scratch directory in the repository's git directory instead, which is on the repository's volume and outside the working tree, and removes it on exit. An explicit `--scratch-root` on another volume is still not checked.
