---
bump: patch
---

### Fixed

- `run-validity.py` sets aside a finished without-arm run's denied call aimed only under its own project memory directory (`<sandbox>/config/projects/<project>/memory`) as a warning. That arm lacks the plugin, so a case asking it to remember a correction always reached its memory, which the sandbox denies, and the run came back INVALID whatever the plugin did.
