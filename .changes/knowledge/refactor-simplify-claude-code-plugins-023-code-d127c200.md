---
bump: patch
---

The knowledge plugin's digest checks do less repeated work: the repository visibility check stops at the first public remote, and the batch page check stops at the first failing gate.
