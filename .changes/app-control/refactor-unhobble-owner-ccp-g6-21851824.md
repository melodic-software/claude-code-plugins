---
bump: patch
---

### Changed

- `map refresh` sends the source questions through read-only `app-control:source-reader` agents grouped per reader as the features' sources allow, running readers in parallel up to the session's subagent limit, in place of one agent per feature file in fixed waves of six. Every feature file is still read, and the before-and-after tree check is unchanged.
