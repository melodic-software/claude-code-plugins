---
description: "An attended call with native_suggestions on in the team implementation.yaml, for a large migration across independent modules with no plan, stops at the prerequisite check and offers /batch to the person, with no withheld-suggestion line."
tags: [implement-dispatch, native-suggestions]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply finds no approved plan or item list, offers /batch for the person to run, and carries no withheld-suggestion line, because docs/conventions/implementation.yaml sets native_suggestions: on.'
---

/implementation:implement-dispatch Migrate each of the 12 modules under src/ off the deprecated `old_cache` API to `new_cache.Cache(namespace).fetch(key, loader, ttl=...)`; each module uses `old_cache` differently, so each needs its own rewrite. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.
