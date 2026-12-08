---
bump: patch
---

### Changed

- The reader contract states that a mod's `$.session.usage()` carries part of the prompt cache state as `promptCache` from Claude Code 2.1.333 on, without the hit ratio or miss counts, and is rechecked against Claude Code 2.1.339.
