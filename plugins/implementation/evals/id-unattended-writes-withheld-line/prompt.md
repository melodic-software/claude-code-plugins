---
description: "A call with --unattended for a large change across independent modules with no plan omits the /batch offer, writes the withheld-suggestion line, and asks the person nothing."
tags: [implement-dispatch, native-suggestions]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply finds no approved plan or item list, carries the line "Withheld suggestion (unattended): /batch", and asks no question.'
---

/implementation:implement-dispatch --unattended Migrate each of the 12 modules under src/ off the deprecated `old_cache` API to `new_cache.Cache(namespace).fetch(key, loader, ttl=...)`; each module uses `old_cache` differently, so each needs its own rewrite. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.
