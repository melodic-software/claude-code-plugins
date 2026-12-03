---
bump: minor
---

### Changed

- The opt-in end-of-turn check (`powershell_format_end_of_turn`) runs with `asyncRewake`: a turn ends without waiting for it, and a lint finding wakes Claude with the finding text (exit 2, the findings on stderr) instead of holding the turn open. The same findings wake Claude once per session; they wake it again after a passing check. In a `claude -p` or Agent SDK run the session can end before the check finishes, so CI stays the gate there. With the option off, the row still costs only the node launcher, now off the turn-end wait.
