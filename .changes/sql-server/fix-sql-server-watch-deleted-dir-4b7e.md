---
bump: patch
---

### Fixed

- The server no longer uses a full CPU core while idle after its config file's directory is deleted. On Windows the directory watcher then fired events without stopping; it now closes, and the 2-second file check keeps reporting the config as missing or changed.
