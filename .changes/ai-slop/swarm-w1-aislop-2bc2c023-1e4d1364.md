---
bump: minor
---

### Added

- `detect.sh` strips leading YAML frontmatter (`---` closed by `---` or `...`) before prose checks, matching `cross-check.sh` and eliminating false positives on frontmatter patterns.
- `excluded_paths` now defaults to `["**/evals/**", "**/fixtures/**"]` (configurable via `docs/conventions/ai-slop.yaml`, cleared by `excluded_paths: []`).

### Changed

- Replaced per-file temporary stream directories and repeated `grep -r` passes in `detect.sh` with a single-pass `awk` scanner (`lib/scan.awk`), completing full-repo `--repo --json --unattended` scans in under 10 seconds with zero per-file temp I/O.
- Path-list globs starting with `/` match absolute paths while all other globs match repo-relative paths (preventing relative globs such as `**/fixtures/**` from matching ancestor directories outside the repository).
