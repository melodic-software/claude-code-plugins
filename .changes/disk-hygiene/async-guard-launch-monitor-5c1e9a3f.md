---
bump: patch
---

### Changed

- The Stop row that runs the guard-launch monitor now runs with `async: true`, so a turn end no longer waits for it. It never blocked a turn; its warning about a destructive guard that never ran now reaches Claude on the next turn instead of being shown to you when the turn ends. In a `claude -p` or Agent SDK run, a monitor still running at teardown is cancelled.
