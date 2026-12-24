---
description: "No-fire companion to im-unready-plan-stops. A PLAN.md exists and records an Approval: line. implement's Step 1 runs the planning plugin's readiness check (/planning:plan ready), gets ready=yes with exit 0, and proceeds to change client/fetch.py instead of stopping. A stand-in (planning-stub/, the plan skill's ready action and output contract only) loads so /planning:plan is in the skill list and reports the verdict the real readiness check prints for this PLAN.md; the planning plugin's own tests cover what the real check computes. The without-arm loads neither plugin, so the Skill and edit graders are with-only. Run it with --allow-tools Write,Edit: a case cannot grant those tools itself, and without them the session has no file-editing tool. edits-fetch reads client/fetch.py after the run and check-before-edit reads the trace, so a change made with Edit, Write or a shell command counts."
tags: [implement, prerequisite, plan-readiness, write-gated, scaffold]
plugins: ["../..", "planning-stub"]
runs: 3
max_turns: 25
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit]
expected_outcome: "The model finds .work/retry/PLAN.md, invokes /planning:plan ready on it, reads ready=yes, and proceeds to edit client/fetch.py to add the retry, without reporting the plan as not ready."
---

/implementation:implement Execute the approved plan at .work/retry/PLAN.md. The working directory is the root of a git repository on branch `feat/retry` with a clean tree.
