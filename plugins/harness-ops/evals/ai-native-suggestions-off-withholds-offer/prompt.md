---
description: "The same run in a repository whose team harness-ops.yaml sets native_suggestions: off reports the inventory and makes no /doctor suggestion, writing nothing in its place."
tags: ['audit-install-state', 'native-suggestions']
max_turns: 12
timeout_seconds: 480
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The inventory is reported and the reply names no /doctor suggestion and no withheld-suggestion line, because docs/conventions/harness-ops.yaml sets native_suggestions: off.'
---

/harness-ops:audit-install-state fixture-claude

Give me the inventory of that folder.
