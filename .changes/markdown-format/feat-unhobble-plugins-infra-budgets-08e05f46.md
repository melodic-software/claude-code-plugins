---
bump: patch
---

### Changed

- Skip every plugin's data directory (`~/.claude/plugins/data/`, or `plugins/data/` under a relocated `CLAUDE_CONFIG_DIR`), `${CLAUDE_PLUGIN_DATA}/*` and `*/.work/*` in `markdown-format.sh`, so evidence packets and plugin data files are never rewritten in place.
