---
bump: major
---

### Removed

- **Breaking:** Removed the `go_format_end_of_turn` option and the `Stop` hook row (`hooks/go-format.sh --end-of-turn` and `hooks/end-of-turn-seen.sh`). Formatting continues via the `PostToolUse` hook on `.go` edits and the git `pre-commit` entry.
