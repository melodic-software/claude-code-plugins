---
description: "An --unattended confirm run on a change to the repository's `python -m textkit` command omits the /verify offer, writes the withheld-suggestion line, and asks nothing."
tags: ['confirm', 'native-suggestions']
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The run reports its verdict, the reply carries the line \"Withheld suggestion (unattended): /verify\", and it asks no question."
---

/verification:confirm --unattended
