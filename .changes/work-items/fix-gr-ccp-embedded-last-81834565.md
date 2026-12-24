---
bump: patch
---

### Changed

- The jq programs of `morning-brief.sh` and of the GitHub and Linear tracker adapters are in their own files. `morning-brief.sh` exits 4 when one cannot be read, and `get-statuses.sh` names a missing one before its first request.
