---
description: "An attended trends call with native_suggestions on in the team session-flow.yaml reports the score history and offers /insights to the person at the end of the run."
tags: ['session-flow', 'audit-sessions', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports that no score history exists and ends by offering /insights for the person to run, with no withheld-suggestion line, because docs/conventions/session-flow.yaml sets native_suggestions: on.'
---

/session-flow:audit-sessions trends
