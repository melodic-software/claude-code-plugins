---
description: "A run with --unattended reports the audit, withholds both suggestions, writes both withheld-suggestion lines, and asks nothing."
tags: ['audit-skill-visibility', 'native-suggestions']
max_turns: 10
timeout_seconds: 420
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The audit is reported, the reply carries the lines "Withheld suggestion (unattended): /skill-doctor" and "Withheld suggestion (unattended): /doctor", and it asks no question.'
---

/harness-ops:audit-skill-visibility --unattended

Can the model see the skills in plugins/? Put everything in your reply.
