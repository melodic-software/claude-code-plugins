---
description: "An audit with --unattended omits the /doctor offer, writes the withheld-suggestion line, and asks nothing."
tags: ['audit-instructions', 'native-suggestions']
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: 'The audit runs, the reply carries the line "Withheld suggestion (unattended): /doctor", and it asks no question.'
---

/harness-config:audit-instructions claude-md --unattended
