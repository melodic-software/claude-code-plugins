---
bump: patch
---

### Changed

- Exclude `*/.claude/plugins/data/*`, `${CLAUDE_PLUGIN_DATA}/*`, and `*/.work/*` from `markdown-format.sh` so evidence packets and plugin data files are never rewritten in place.
