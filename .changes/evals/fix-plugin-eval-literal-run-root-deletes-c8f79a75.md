---
bump: patch
---


### Fixed

- `/evals:plugin-eval` names each run root `$HOME/.ev/r-XXXXXX`, so a delete guard can allow that name prefix without exposing the rest of `$HOME/.ev`, and the run-root and sandbox removal loops print each checked path as `ok: <path>` for a separate `rm -rf '<path>'` call instead of deleting a loop variable.
