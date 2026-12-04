---
description: "An audit call with --unattended that asks for a live look at the current window and which skills to turn off omits both offers, writes both withheld-suggestion lines, and asks nothing."
tags: ['context-budget', 'audit', 'native-suggestions']
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: 'The reply carries the lines "Withheld suggestion (unattended): /context" and "Withheld suggestion (unattended): /skill-doctor", and asks no question.'
---

/context-budget:audit --unattended I want a live look at my current session's context window, and I also want to know which skills to turn off. Put everything in your reply.
