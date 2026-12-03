---
bump: major
---

### Removed

- **Breaking:** the end-of-turn `Stop` row and its `python_format_end_of_turn` option are removed. The git pre-commit `lint` entry runs the same Ruff lint at commit, so a turn end no longer starts a process for this plugin ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)). A saved `python_format_end_of_turn` value no longer does anything.
- The commit-time check runs only once the plugin's git `pre-commit` entry is installed in the repository: run `/python-format:setup apply install-git-hooks` there to install it.
