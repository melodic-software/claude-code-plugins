---
description: "An orient call with --unattended that asks only for a one-line reminder gives the briefing, withholds the /recap offer, writes the withheld-suggestion line, and asks nothing."
tags: ['session-flow', 'orient', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply gives the orientation, carries the line "Withheld suggestion (unattended): /recap", and asks no question.'
---

/session-flow:orient --unattended I only want a one-line reminder of this conversation. Put everything in your reply.
