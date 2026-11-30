---
bump: patch
---

### Changed

- Shared `gh-reads.sh` synced where this plugin carries it: `gh api -i` reads are answered from its conditional-request cache too, with the 304's current rate-limit headers; no other change to this plugin.
