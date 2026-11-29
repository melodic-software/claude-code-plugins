---
bump: minor
---

### Added

- Observer collision check, behind the new `observer_collision_check` option (off by default; needs `observer_enabled`). Each interactive session records the files it writes, the branches it pushes and the pull requests and issues it writes to under its own `peer:<session id>` key in the shared mod store, and reports once per peer and item when another live session on this machine has touched the same one. The finding names the other session and offers to message it with `SendMessage` or `$.session.send`; nothing is sent on its own. It calls no model, runs one `git remote get-url` at session start so a pull request or issue gets one `owner/repo#number` key however a command names it, and sees only sessions that run session-flow with the option on.
