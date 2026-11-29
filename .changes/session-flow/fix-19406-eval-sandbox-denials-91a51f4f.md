---
bump: patch
---

### Fixed

- `/session-flow:retro` takes its session data directory from `EVAL_RETRO_SESSION_DATA_DIR` when
  that is set, skipping the transcript-source resolver, the session-file lookup and the docs fetch
  for a missing transcript or `memory/` folder. The six session-mode retro eval cases set it to a
  workspace directory, so a run no longer reaches for the sandbox's own config directory. Unset,
  the skill resolves paths as before.
