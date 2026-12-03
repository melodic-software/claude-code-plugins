---
bump: minor
---

### Removed

- The end-of-turn Stop check and its `python_format_end_of_turn` option, so a turn end no longer starts a process for this plugin. The same Ruff lint runs at commit from the plugin's pre-commit `lint` entry, installed per repository with `/python-format:setup apply install-git-hooks`. A `python_format_end_of_turn` value left in your settings is ignored.
