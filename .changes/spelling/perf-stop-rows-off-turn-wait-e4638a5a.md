---
bump: major
---

### Removed

- **Breaking:** the end-of-turn Stop row and its `spelling_end_of_turn` option are removed, so the plugin registers no Claude Code hook and starts no process when a turn ends. The git pre-commit `lint` entry runs the same check at commit. `spelling_enabled` now turns only the session-start probe on or off, and the optional `jq` prerequisite, used only by that row, is gone ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
- The commit-time check runs only once the plugin's git `pre-commit` entry is installed in the repository: run `/spelling:setup apply install-git-hooks` there to install it.
