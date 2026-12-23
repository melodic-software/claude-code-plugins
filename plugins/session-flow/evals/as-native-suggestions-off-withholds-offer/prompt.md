---
description: "A trends call in a repository whose team session-flow.yaml sets native_suggestions: off reports the score history and makes no /insights offer, writing nothing in its place."
tags: ['session-flow', 'audit-sessions', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports that no score history exists and names no /insights offer and no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: off.'
---

/session-flow:audit-sessions trends
