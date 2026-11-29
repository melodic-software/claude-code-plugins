---
bump: minor
---

### Changed

- The pre-commit `lint` entry, `lint-full.sh` and the end-of-turn run use ShellCheck's default severity (`style`) instead of `warning`, so an `info` or `style` finding on an added line, such as SC2016, now blocks. This matches the ci-workflows `shellcheck` action, which passes no `--severity` by default.

### Added

- `shellcheck_severity` in `docs/conventions/bash-format.yaml` sets the minimum severity the git hooks pass to ShellCheck (`error`, `warning`, `info` or `style`), so a repository whose CI lints at another severity can match it. Any other value is named on stderr and ignored.
