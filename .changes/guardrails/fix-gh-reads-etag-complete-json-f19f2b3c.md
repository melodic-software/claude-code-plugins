---
bump: patch
---

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a reply that opens as JSON but does not parse, and drops such a stored copy before the next read so that read fetches in full; before, one cut-off reply was replayed on every "not modified" answer and never expired. Needs `jq`; without it, behavior is unchanged.
