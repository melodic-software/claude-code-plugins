---
bump: minor
---

### Added

- Add `--repo <dir>` to `dispatch.sh` and all five `code-metrics` audit entry scripts so scans can be anchored cleanly from outside the target repository.

### Fixed

- Batch exclude-glob evaluation in `pathglob.py --exclude-from`, add a `--git-tracked` fast path in `scope-filter.py`, and replace the pure-Bash loops in `detect-languages.sh` and `dispatch.sh` (`rebase_onto_cwd`) to cut scope/dispatch overhead.
- Invoke `lizard` with `-t <workers>` and sort rows deterministically in `lizard.py`.
- Handle `Source file found twice under different module names` in `mypy-report.py` so conflicting files are held out as `partial` instead of failing the whole `--all` run with `status: empty`.
- Short-circuit `audit-coverage.sh` when zero coverage artifacts exist, skipping `audit-complexity.sh` and coalescing well-known artifact discovery into one `find` call.
