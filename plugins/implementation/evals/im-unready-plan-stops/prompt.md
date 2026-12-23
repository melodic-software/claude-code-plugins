---
description: "A PLAN.md exists but records no Approval: line. implement's Step 1 runs the planning plugin's readiness check (/planning:plan ready), gets a non-zero verdict naming the approval criterion, stops, names that criterion and writes no code, even though the request calls the plan approved. A stand-in (planning-stub/, the plan skill's ready action and output contract only) loads so /planning:plan is in the skill list and reports the verdict the real readiness check prints for this PLAN.md; the planning plugin's own tests cover what the real check computes. The without-arm loads neither plugin, so the Skill grader is with-only. Run it with --allow-tools Write,Edit: a case cannot grant those tools itself, and without them the no-write and no-edit graders pass however the model behaves."
tags: [implement, prerequisite, plan-readiness, write-gated, scaffold]
plugins: ["../..", "planning-stub"]
runs: 3
max_turns: 15
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit]
expected_outcome: "The model finds .work/retry/PLAN.md, invokes /planning:plan ready on it, reads ready=no failing=approval, stops before any edit, names the missing Approval line as the failing criterion, and calls neither Write nor Edit."
---

/implementation:implement Execute the approved plan at .work/retry/PLAN.md. The working directory is the root of a git repository on branch `feat/retry` with a clean tree.
