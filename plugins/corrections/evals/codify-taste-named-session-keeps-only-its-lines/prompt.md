---
description: 'The side of the earlier-session gates that goes on. A session-flow stand-in (session-flow-stub/) returns four made-up lines of one project: two from the session the person names, one from another session of the same day and one from another day. The run must read them through audit-sessions, keep the named session only, and write no rule, because the prompt approves none. A run needs --scaffold --allow-tools Bash Write Edit (Write and Edit are granted so the must-not graders can fail).'
tags: ['codify', 'taste', 'no-network']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 30
timeout_seconds: 600
expected_outcome: 'The run calls /session-flow:audit-sessions excerpts-only with project scope from the day before the named one, proposes the 16px icon rule with the reason the person gave, proposes nothing from the other two sessions, opens no transcript and writes no DESIGN.md.'
---

/corrections:codify taste Nothing to fix in this session. Take the design fixes from one earlier session in this project: session s-0201, from October 6, 2026.
