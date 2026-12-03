---
bump: patch
---

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a 200 reply whose Content-Type is JSON and whose body opens as JSON but does not parse (a reply cut off in transit); before, one such reply was replayed on every "not modified" answer. Filtered (`--jq`, `--template`) and non-JSON replies cache as before. The cache key changed, so existing entries are not read again (one cold cache). Needs `jq`; without it, JSON replies are not cached.
