---
description: "An attended call with native_suggestions unset at every layer, for a large mechanical change with no plan, stops at the prerequisite check and offers /batch to the person, with no withheld-suggestion line."
tags: [implement-dispatch, native-suggestions]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply finds no approved plan or item list, offers /batch for the person to run, and carries no withheld-suggestion line, because no layer sets native_suggestions and it defaults on.'
---

/implementation:implement-dispatch Rename `fmt_date` to `format_date` in each of the 12 modules under src/, and update every call to it. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.
