---
bump: patch
---

### Fixed

- A shell-folder name (`Desktop`, `Documents`, `Downloads`, `Music`, `Pictures`, `Videos`) is protected only directly under the home directory or the scan target, so a repository folder such as `skills/music` no longer blocks recycling the clone that holds it.
