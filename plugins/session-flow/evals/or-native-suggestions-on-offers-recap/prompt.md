---
description: "An attended orient call that asks only for a one-line reminder of the conversation, with native_suggestions on in the team session-flow.yaml, gives the briefing and offers /recap to the person."
tags: ['session-flow', 'orient', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply gives the orientation and offers /recap for the person to run, with no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: on.'
---

/session-flow:orient I only want a one-line reminder of this conversation.
