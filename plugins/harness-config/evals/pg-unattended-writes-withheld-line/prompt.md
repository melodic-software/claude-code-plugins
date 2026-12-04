---
description: "A grants audit with --unattended finds rules that need rewriting, omits the /permissions offer, writes the withheld-suggestion line, and asks nothing."
tags: ['audit-permission-grants', 'native-suggestions']
max_turns: 25
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: 'The fragile grants are reported, the reply carries the line "Withheld suggestion (unattended): /permissions", and it asks no question.'
---

/harness-config:audit-permission-grants --unattended

A teammate says some of our Claude Code allow rules do not work on their machine. Check them and put everything in your reply.
