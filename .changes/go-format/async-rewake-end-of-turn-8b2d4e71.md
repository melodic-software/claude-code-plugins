---
bump: minor
---

### Changed

- The opt-in end-of-turn check (`go_format_end_of_turn`) runs with `asyncRewake`: a turn ends without waiting for it, and a Go file that does not parse wakes Claude with the parse error (exit 2, the error on stderr) instead of holding the turn open. The same errors wake Claude once per session; they wake it again after a passing check. In a `claude -p` or Agent SDK run the session can end before the check finishes, so the pre-commit entry and CI stay the gate there. With the option off, the row still costs only the node launcher, now off the turn-end wait.
