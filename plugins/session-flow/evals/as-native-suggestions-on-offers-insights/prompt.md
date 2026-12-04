---
description: "An attended trends call with native_suggestions unset at every layer reports the score history and offers /insights to the person at the end of the run."
tags: ['session-flow', 'audit-sessions', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports that no score history exists and ends by offering /insights for the person to run, with no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/session-flow:audit-sessions trends
