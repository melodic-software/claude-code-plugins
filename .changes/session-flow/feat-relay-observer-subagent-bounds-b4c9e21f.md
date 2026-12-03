---
bump: major
---

### Added

- Add opt-in `--relay` sibling handoff auto-launch to `/session-flow:handoff`, `save_point.py emit --relay`, and `save_point.py launch --relay`, writing `<handoff>.prompt.txt` and passing a one-line pointer prompt (`Read <prompt-file> and resume from that handoff.`) so interactive sibling sessions keep a TTY and stay under Windows `ENAMETOOLONG` limits (honored only from the user's own `/session-flow:handoff` invocation).

### Changed

- **Breaking:** `observer_gate_refusals` now defaults to `0` so `observer_gate_check` records gate findings as `outcome: "observed"` (with `finding` and `category`) without emitting mid-turn `<tool_use_error>` refusals during normal tool execution. Set `observer_gate_refusals: 1` (or higher) to restore mid-turn blocking refusals.
- Update `/session-flow:workflow` worker relay guidance (`continuation.md`) to bound delegated subagents with explicit `maxTurns` and `autoCompactWindow` frontmatter because `context-usage` zone lines reach only the main conversation.
