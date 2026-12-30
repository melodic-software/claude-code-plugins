---
bump: patch
---

### Fixed

- With the rule `ps-unparsable-dynamic-invocation` allowed, the guard read `Invoke-Expression; git reset --hard` without its separator, so it allowed the git command that follows. It now checks that command, as it already did after `iex`.
