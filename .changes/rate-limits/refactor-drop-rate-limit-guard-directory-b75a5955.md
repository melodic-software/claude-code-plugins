---
bump: major
---

### Removed

- **Breaking:** `/rate-limits:setup` no longer looks for or moves the `~/.claude/rate-limit-guard/` directory the plugin used before its rename to `rate-limits`. `check` drops its row for that directory, and `apply`, which did nothing else, is gone. The module and the stop hook already ignored the old directory. If you still have it, move it by hand: end any session still running the plugin under its old name; if your `statusLine` command names a path under `~/.claude/rate-limit-guard/`, remove or change that command; to keep the old stop records, put the lines of `~/.claude/rate-limit-guard/stop-events.jsonl` before those in `~/.claude/rate-limits/stop-events.jsonl`, or move the file there if there is none yet; then delete `~/.claude/rate-limit-guard/`.
