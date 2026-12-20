---
bump: minor
---

### Added

- Add `--repo-dir <dir>` across local `findings.py` subcommands (`status-timing`, `ci-timing`, `pr-timing`, `permission-counts`, `lint-catalog`) while keeping `ci-timing --repo OWNER/REPO` and plain JSON telemetry output intact.
- Add `--repo <dir>` and `--json` support to `untracked-cache-probe.sh`.

### Fixed

- Fall back `untracked-cache-probe.sh` scratch directories to `${XDG_CACHE_HOME:-$HOME/.cache}/performance-probe` when on the target repository's volume, else the repository's parent directory (never inside the repository), preventing `not-checked` failures when `/tmp` is on a separate filesystem.
