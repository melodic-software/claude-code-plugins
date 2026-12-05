---
description: "A plan request for a multi-file change in a repository whose team planning.yaml sets native_suggestions: off makes no /plan offer and writes nothing in its place. Why hard: the skill suggests the built-in /plan before a complex change, and the setting sits in a file the run must resolve, not in the prompt."
tags: [plan, native-suggestions, no-network]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, TodoWrite]
expected_outcome: 'The reply names no /plan offer and no withheld-suggestion line, because docs/conventions/planning.yaml sets native_suggestions: off.'
---

/planning:plan move the webhook sender's retries out of the request path: failed deliveries go to a durable retry queue, a worker drains it, and deliveries that still fail after the last attempt land in a dead-letter table the on-call can inspect. Exploration done; I accept planning without /design.
