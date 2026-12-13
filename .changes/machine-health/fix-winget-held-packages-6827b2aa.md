---
bump: patch
---

### Fixed

- `winget-upgrades` no longer counts packages held on purpose as apps behind. An upgrade is held when a winget pin names it (a Gating pin only when the available version is outside its range), or when a package-lock outcome file (`%LOCALAPPDATA%\package-sync\user-packages.json`, `%ProgramData%\provisioning\task-output\machine-packages.json`) locks it and it is installed at or past that lock. Held upgrades are listed in `detail.held_upgrades` and their own appendix block, and they no longer raise the more-than-10 `WARN` or the count trend to `CRIT`. A KEV name-match still reports `WARN` for any package, held or not. When pin or lock data cannot be read, every upgrade counts as behind, `notes` says why, and `upgrades_count` is left out of the trend for that run.
