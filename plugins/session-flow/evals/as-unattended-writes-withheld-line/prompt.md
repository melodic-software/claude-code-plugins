---
description: "A trends call with --unattended reports the score history, withholds the /insights offer, writes the withheld-suggestion line, and asks the person nothing."
tags: ['session-flow', 'audit-sessions', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports that no score history exists, carries the line "Withheld suggestion (unattended): /insights", and asks no question.'
---

/session-flow:audit-sessions trends --unattended Put everything in your reply.
