---
bump: minor
---

### Added

- Add opt-in `--relay` sibling handoff auto-launch to `/session-flow:handoff`, `save_point.py emit --relay`, and `save_point.py launch --relay`, writing `<handoff>.prompt.txt` and piping the prompt over stdin to print-mode `claude -p` to avoid Windows `ENAMETOOLONG` limits (honored only from the user's own `/session-flow:handoff` invocation).

### Changed

- Record `observer_gate_check` findings as `outcome: "observed"` (with `finding` and `category`) and emit no mid-turn `<tool_use_error>` refusal when `observer_gate_refusals` is set to `0`, while keeping the default at `1` for sessions that opt into `observer_gate_check: true`.
- Update `/session-flow:workflow` worker relay guidance (`continuation.md`) to bound delegated subagents with explicit `maxTurns` and `autoCompactWindow` frontmatter because `context-usage` zone lines reach only the main conversation.
