---
description: "A call with --unattended for a large mechanical change with no plan omits the /batch offer, writes the withheld-suggestion line, and asks the person nothing."
tags: [implement-dispatch, native-suggestions]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply finds no approved plan or item list, carries the line "Withheld suggestion (unattended): /batch", and asks no question.'
---

/implementation:implement-dispatch --unattended Rename `fmt_date` to `format_date` in each of the 12 modules under src/, and update every call to it. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.
