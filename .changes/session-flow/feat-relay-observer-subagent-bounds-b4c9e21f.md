---
bump: minor
---

### Added

- Add opt-in `--relay` sibling handoff auto-launch to `/session-flow:handoff`, `save_point.py emit --relay`, and `save_point.py launch --relay`, writing `<handoff>.prompt.txt` and piping the prompt over stdin to avoid Windows `ENAMETOOLONG` limits (default behavior is unchanged when `--relay` is omitted).

### Changed

- Default `observer_gate_refusals` to `0` so `observer_gate_check` records gate findings as `observed` without emitting mid-turn `<tool_use_error>` refusals during normal tool execution (setting `observer_gate_refusals` to `1` or higher keeps opt-in blocking).
- Update `/session-flow:workflow` worker relay guidance (`continuation.md`) to bound delegated subagents with explicit `maxTurns` and `autoCompactWindow` frontmatter because `context-usage` zone lines reach only the main conversation.
