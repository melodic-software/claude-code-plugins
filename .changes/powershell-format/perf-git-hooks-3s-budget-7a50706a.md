---
bump: patch
---

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.
- `entries.json` lists the removed pre-commit `lint` entry under `retiredEntries` (no entry carries its PSScriptAnalyzer check at commit), so a local or shared install made before this release is reported by `/powershell-format:setup check`, and `apply install-git-hooks` removes its copy and marker.
