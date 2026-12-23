---
bump: major
---

### Removed

- **Breaking:** the plugin no longer reads or moves the `~/.claude/context-guard/` directory it used before its rename to `context-usage`. The module no longer falls back to a `zones.json` or a compaction marker there, `scripts/context-zone.sh` no longer falls back to a snapshot there, `/context-usage:setup check` drops its row for that directory, and `/context-usage:setup apply` no longer moves it. If you still have that directory, move it by hand: create `~/.claude/context-usage/context/` with mode 700; move `~/.claude/context-guard/zones.json` to `~/.claude/context-usage/zones.json` unless that file already exists; move each `~/.claude/context-guard/context/*.compacted` file to `~/.claude/context-usage/context/`, never over one already there; if your `statusLine` runs `~/.claude/context-guard/cache-line.mjs`, run `/context-usage:setup apply cache-line` and change that path to `~/.claude/context-usage/cache-line.mjs`. Then end any session still running the plugin under its old name and delete `~/.claude/context-guard/`.
