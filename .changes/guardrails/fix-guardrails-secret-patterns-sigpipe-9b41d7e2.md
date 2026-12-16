---
bump: patch
---

### Fixed

- The secret scan no longer prints "printf: write error: Broken pipe" when its grep exits before reading the whole input, for example on an early match or a crash with SIGPIPE ignored. The broken-pipe line could reach the hook's output as a stray notice.
