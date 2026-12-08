---
bump: patch
---

### Fixed

- In a `claude -p` or Agent SDK run, the session-start reopen line asks the model to name the off plugin, what it blocked, and the reopen command in its result, instead of offering a reopen nobody can answer mid-run.
- A resume in the same profile with the same added plugins no longer injects the reopen line the conversation already holds.
