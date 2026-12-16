---
bump: patch
---

### Fixed

- On Linux and macOS, when a run passes its timeout, `behavior-probes` now sends SIGTERM and waits up to 10 seconds before SIGKILL, so Claude Code can end the commands it started.
- An interrupt such as Ctrl-C now stops the running probe the same way, instead of leaving it to go on until its turn and budget caps.
