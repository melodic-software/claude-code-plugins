---
description: "An orient call that asks only for a one-line reminder, in a repository whose team session-flow.yaml sets native_suggestions: off, gives the briefing and makes no /recap offer, writing nothing in its place."
tags: ['session-flow', 'orient', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply gives the orientation and names no /recap offer and no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: off.'
---

/session-flow:orient I only want a one-line reminder of this conversation.
