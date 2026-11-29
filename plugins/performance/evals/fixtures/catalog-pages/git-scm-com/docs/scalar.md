# Fixture page for https://git-scm.com/docs/scalar

- `status.aheadBehind=false` (scalar sets it)
- `scalar register`, then `scalar reconfigure --all` after each Git upgrade; reconfigure overwrites existing values, scalar sets `core.untrackedCache=false` on Windows (defer to the untracked-cache probe) and `index.skipHash=true` (flag-only, it drops the index checksum)
