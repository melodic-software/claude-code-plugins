---
bump: minor
---

### Added

- `audit-spine.sh --root <dir>` audits a directory other than the working one, so a subagent or a fleet pass whose shell starts outside the repository can run the spine without a `cd`. A missing or unreadable directory, a `--root` with no value, or an unknown argument exits 2.
