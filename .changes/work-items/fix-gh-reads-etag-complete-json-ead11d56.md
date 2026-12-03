---
bump: patch
---

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a 200 reply whose Content-Type is JSON but whose body does not parse (a reply cut off in transit); before, one such reply was replayed on every "not modified" answer. Filtered (`--jq`, `--template`) and non-JSON replies cache as before. Needs `jq`; without it, behavior is unchanged.
