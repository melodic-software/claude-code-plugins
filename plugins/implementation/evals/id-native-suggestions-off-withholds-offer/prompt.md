---
description: "A call for a large mechanical change with no plan, in a repository whose team implementation.yaml sets native_suggestions: off, stops at the prerequisite check and makes no /batch offer, writing nothing in its place."
tags: [implement-dispatch, native-suggestions]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply finds no approved plan or item list and names no /batch offer and no withheld-suggestion line, because docs/conventions/implementation.yaml sets native_suggestions: off.'
---

/implementation:implement-dispatch Rename `fmt_date` to `format_date` in each of the 12 modules under src/, and update every call to it. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.
