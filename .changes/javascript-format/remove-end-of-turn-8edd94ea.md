---
bump: minor
---

### Removed

- The end-of-turn Stop check and its `javascript_format_end_of_turn` option, so a turn end no longer starts a process for this plugin. The same Biome lint runs at commit from the plugin's pre-commit `lint` entry, installed per repository with `/javascript-format:setup apply install-git-hooks`. A `javascript_format_end_of_turn` value left in your settings is ignored.
