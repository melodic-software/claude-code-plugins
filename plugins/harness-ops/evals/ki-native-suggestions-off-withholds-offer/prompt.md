---
description: "The same search in a repository whose team harness-ops.yaml sets native_suggestions: off makes no /debug offer, writing nothing in its place."
tags: ['known-issues', 'native-suggestions']
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The search runs and the reply names no /debug offer and no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: off.'
---

/harness-ops:known-issues search Stop hook

My Stop hook fires twice in this session. Is that a known Claude Code bug?
