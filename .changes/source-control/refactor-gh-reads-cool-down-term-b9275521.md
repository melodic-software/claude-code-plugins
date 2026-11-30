---
bump: patch
---

### Changed

- Shared `gh-reads.sh` synced where this plugin carries it ([#20261](https://github.com/melodic-software/claude-code-plugins/pull/20261)): internal names say cool-down instead of hold; no behavior change. A correction to the previous entry: `page_cap` takes at most six digits in every layer, environment included; only the `cooldown_*` floors apply to settings files alone.
