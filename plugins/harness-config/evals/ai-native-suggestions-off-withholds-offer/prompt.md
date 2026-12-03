---
description: "The same audit in a repository whose team harness-config.yaml sets native_suggestions: off makes no /doctor offer, writing nothing in its place."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs and the reply names no /doctor offer and no withheld-suggestion line, because docs/conventions/harness-config.yaml sets native_suggestions: off.'
---

/harness-config:audit-instructions claude-md
