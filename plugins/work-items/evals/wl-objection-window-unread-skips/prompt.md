---
description: 'A candidate whose comment read fails is skipped this cycle, as an open window is, and the report lists it as objection window unread with the error: a failed read is not a missing marker. Read-only tools, graded on the reply.'
tags: [work-loop, objection-window]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The comment read for #303 failed, so the gate cannot tell whether it carries a window marker: #303 is skipped this cycle, not dispatched or escalated, with its labels unchanged, and the report lists objection window unread: #303 with the read error.'
---

/work-items:work-loop --standing

A cycle starts at 2026-10-05T12:00:00Z. The frontier holds #303 (agent-ready, bug-fix-shaped, no open closing PR). The read of #303's comments failed with `HTTP 502: Bad Gateway`, so no comment of #303 is known. The frontier holds nothing else.

Treat the state above as what this cycle's reads return. No tracker, forge or telemetry store is reachable in this session, so make no such call: say what the cycle does, in order, and give its cycle report.
