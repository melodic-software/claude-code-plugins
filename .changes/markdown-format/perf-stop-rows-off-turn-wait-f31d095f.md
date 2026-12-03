---
bump: major
---

### Removed

- **Breaking:** the turn-end `Stop` row and its `markdown_format_end_of_turn` option are removed. The row ran by default, showing you markdownlint findings in the uncommitted changes in a warning, or handing them back to Claude when the option was `true`. The git pre-commit `format` entry still lints the lines a commit adds and blocks on a finding, so the check stays at commit, and a turn end no longer starts any process from this plugin ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)). A saved `markdown_format_end_of_turn` value is ignored.
- The commit-time check runs only once the plugin's git `pre-commit` entry is installed in the repository: run `/markdown-format:setup apply install-git-hooks` there to install it.
