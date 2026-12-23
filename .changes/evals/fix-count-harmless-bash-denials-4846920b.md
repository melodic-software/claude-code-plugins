---
bump: patch
---

### Fixed

- `run-validity.py --count-unread-denials` counts a run whose denied call no `tool_used` grader's `input_match` matches, as "Counted denials" says, instead of failing it because a grader names the same tool. A match on the call's plain text, such as a `git push` on a second line, a pattern or input that Python and JavaScript may read differently, and a denied call whose tool the trace does not name, keep the run INVALID.
