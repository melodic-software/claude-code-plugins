---
bump: patch
---

### Fixed

- The end-of-turn Stop row now sets `async: true` beside `asyncRewake`, so it runs in the background: on Claude Code 2.1.335 `asyncRewake` alone left the turn waiting for the hook. The exit-2 wake on a finding is unchanged ([#20916](https://github.com/melodic-software/claude-code-plugins/issues/20916)).
