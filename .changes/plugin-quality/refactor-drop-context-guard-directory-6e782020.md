---
bump: patch
---

### Removed

- The context-zone reader reads snapshots only from `~/.claude/context-usage/`, no longer from `~/.claude/context-guard/`, which the `context-usage` plugin used before its rename. If you still run that plugin under its old name, install `context-usage@melodic-software` in its place; until then the zone reads as unknown.
