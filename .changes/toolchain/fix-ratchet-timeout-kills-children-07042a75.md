---
bump: patch
---

### Fixed

- Shared `ratchet.py` stops everything a counter's command started, not only its shell, when the command runs past its 300 s limit or the ratchet is stopped by Ctrl-C, SIGTERM or SIGHUP. The command runs in its own session, and its process group gets SIGTERM, then SIGKILL after 5 s; on Windows, `taskkill /T` ends its process tree. A timed-out counter's children, such as a type checker, no longer keep running after the `HARNESS FAIL` message ([#22093](https://github.com/melodic-software/claude-code-plugins/issues/22093)).
