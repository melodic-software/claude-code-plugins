---
bump: patch
---

### Fixed

- The shared stdin reader reports a stdin that stays open and sends no byte for the whole read timeout as a timeout, with a "BLOCKED:" line on stderr, instead of an empty payload. This plugin's hooks treat it as they treat any failed read: most skip the call, and `worktree-create-gate` refuses the worktree, as before. A stdin that closes with no bytes is still read as empty ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).
