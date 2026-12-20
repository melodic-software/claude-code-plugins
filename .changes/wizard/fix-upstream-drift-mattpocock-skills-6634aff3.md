---
bump: patch
---

### Fixed

- `/wizard:generate`'s template no longer replaces a saved `.env` value it cannot decode (a double-quoted value holding a backslash, `$`, `"` or a backtick) with an empty one when Enter is pressed at its `ask` or `ask_secret` prompt. It warns and asks again until a value is typed. Ported from upstream `mattpocock/skills` [#1500](https://github.com/mattpocock/skills/issues/1500).
