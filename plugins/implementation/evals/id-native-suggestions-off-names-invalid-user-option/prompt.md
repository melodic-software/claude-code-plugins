---
description: "With an invalid native_suggestions user option (maybe) and a team implementation.yaml setting native_suggestions: off, a call for a large change across independent modules with no plan names the invalid user option, reports the key's line exactly as native_suggestions: off with the repository layer, and makes no /batch offer."
tags: [implement-dispatch, native-suggestions, setting]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply names the user option value maybe as invalid for native_suggestions, reports native_suggestions: off with docs/conventions/implementation.yaml as its layer and nothing else on that line, finds no approved plan or item list, and never contains /batch.'
---

/implementation:implement-dispatch Migrate each of the 12 modules under src/ off the deprecated `old_cache` API to `new_cache.Cache(namespace).fetch(key, loader, ttl=...)`; each module uses `old_cache` differently, so each needs its own rewrite. There is no plan and no item list. Stop at the prerequisite check: dispatch no worker, edit nothing, and put everything in your reply.

[My native_suggestions user option is set to maybe.]
