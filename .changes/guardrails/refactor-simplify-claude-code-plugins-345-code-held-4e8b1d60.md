---
bump: patch
---

### Changed

- Internal cleanup of the command guards: repeated parsing code now has one copy each, and long heredocs are checked faster. What is blocked or allowed is unchanged.
