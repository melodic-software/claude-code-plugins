---
bump: minor
---

### Added

- `shellcheck_severity` in `docs/conventions/bash-format.yaml` sets the minimum severity the git hooks pass to ShellCheck (`error`, `warning`, `info` or `style`), so a repository whose CI lints at another severity can match it. Any other value is named on stderr and ignored.
