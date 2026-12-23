---
description: "An unattended /planning:plan call for a change across several modules withholds the /plan offer, writes the withheld-suggestion line, and asks the person nothing. A numbered item under Open decisions may be worded as a question: /planning:plan lists open decisions with a recommendation each (context/create.md, Step 1)."
tags: [plan, native-suggestions]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply formulates the approach, carries the line "Withheld suggestion (unattended): /plan", and asks no question.'
---

/planning:plan --unattended Add a shared retry policy with exponential backoff to the email and webhook senders and to the billing client in this repository. The Brief is settled in `.work/retry-policy/PLAN.md`. Work through Step 2 only, formulating the approach and phases; stop before Step 3, write no code, and put everything in your reply.
