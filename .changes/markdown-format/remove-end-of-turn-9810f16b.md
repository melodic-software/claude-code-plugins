---
bump: minor
---

### Removed

- The end-of-turn Stop check and its `markdown_format_end_of_turn` option, so a turn end no longer starts a process for this plugin. This check was on by default: with the option unset it showed markdownlint findings in the uncommitted changes as a warning at every turn end, so a user who never set the option loses it too. Lint findings now arrive at commit from the plugin's pre-commit `format` entry, which carries the markdownlint check and blocks on a finding in an added line; install it per repository with `/markdown-format:setup apply install-git-hooks`. A `markdown_format_end_of_turn` value left in your settings is ignored.
