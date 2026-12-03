---
bump: minor
---

### Removed

- The end-of-turn Stop check and its `actionlint_end_of_turn` option are removed, so a turn end no longer starts a process for this plugin and it registers no Claude Code hook. The same lint runs at commit from the plugin's pre-commit `lint` entry; install it per repository with `/actionlint:setup apply install-git-hooks`. `actionlint_enabled` now turns only the session-start probe on or off.
