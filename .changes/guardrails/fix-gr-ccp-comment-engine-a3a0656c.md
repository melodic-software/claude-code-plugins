---
bump: patch
---

### Changed

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.
