---
bump: patch
---

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` removes the stamped copy and the marker itself. A decline of a retired entry does not carry to a current one.
- `entries.json` lists the removed pre-commit `lint` entry under `retiredEntries`, so a local or shared install made before this release is reported by `/powershell-format:setup check`, and `apply install-git-hooks` removes its copy and marker.
