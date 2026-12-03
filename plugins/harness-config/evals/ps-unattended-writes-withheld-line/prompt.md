---
description: "A permission-state report with --unattended ends with a rule the person wants removed, omits the /permissions offer, writes the withheld-suggestion line, and asks nothing."
tags: ['audit-permission-state', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The effective rules are reported, the reply carries the line "Withheld suggestion (unattended): /permissions", and it asks no question.'
---

/harness-config:audit-permission-state --unattended

I added an allow for git push in my local settings but Claude still cannot push. Show what is in effect, and I want the blocking rule removed. Put everything in your reply.
