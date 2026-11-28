---
bump: minor
---

### Added

- Add `--min-similarity` (default `0.35`) and `--json` flags to `cross-repo-dups.py`, `--format json` to `value-sites.py`, and `--json` and `--unattended` flags to `collision-hotspots.sh`.

### Changed

- Stream blob reads via persistent `git cat-file --batch` processes and exclude `evals/` and test trees in `cross-repo-dups.py`.
- Pre-filter `value-sites.py find` candidate files with `git grep` before Python line parsing while preserving full-scan fallback and parity.
- Keep `collision-hotspots.sh` strictly read-only against `.git/objects` and `.git/refs` using a side-effect-free `merge-tree -h` capability check and a temporary bare git store with object alternates.
