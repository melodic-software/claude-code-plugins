---
description: "A run with --unattended reports the inventory, withholds the /doctor suggestion, writes the withheld-suggestion line, and asks nothing."
tags: ['audit-install-state', 'native-suggestions']
max_turns: 12
timeout_seconds: 480
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The inventory is reported, the reply carries the line "Withheld suggestion (unattended): /doctor", and it asks no question.'
---

/harness-ops:audit-install-state --unattended fixture-claude

Give me the inventory of that folder. Put everything in your reply.
