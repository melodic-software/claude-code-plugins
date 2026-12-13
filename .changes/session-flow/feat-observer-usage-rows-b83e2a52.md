---
bump: minor
---

### Added

- The session observer's usage file now counts check triggers dropped because a check was already running: the next check's row carries `busyDropped` when one or more were dropped.
- Opening a finding's Why view now writes a `why_opened` usage row with the finding's category and key.
- Dismissing a finding, or pausing with `/observer off` while one is shown, now appends a `Dismissed` line to its running-retro ledger entry, and running-retro lists dismissed among a live finding's statuses.

### Fixed

- The README's session observer summary now names the band's hotkeys `5` to `9` instead of `1`, `2`, `3` and `0`.
