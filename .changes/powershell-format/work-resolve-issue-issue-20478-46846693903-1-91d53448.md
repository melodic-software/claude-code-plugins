---
bump: patch
---

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.
