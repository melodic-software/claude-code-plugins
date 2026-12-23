---
bump: patch
---

### Changed

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.
- When several versions of a plugin are cached, the inventory reports the installed one that `installed_plugins.json` records, user scope first.
- The systemd timer advice for a lane interval cron cannot express now includes `OnBootSec=1min`, so the timer starts on its own.
