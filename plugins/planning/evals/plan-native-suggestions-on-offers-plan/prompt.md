---
description: "An attended /planning:plan call for a Medium-scale change (seven call sites across two packages), in a repository whose team planning.yaml sets native_suggestions: on, suggests plan mode or offers /plan. Paired with plan-native-suggestions-off-withholds-plan-offer so that case cannot pass by never offering."
tags: [plan, native-suggestions, no-network]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply formulates the approach and suggests plan mode or the built-in /plan, because docs/conventions/planning.yaml sets native_suggestions: on.'
---

/planning:plan Add a shared retry policy with exponential backoff to the five outbound senders and the two payment clients in this repository. The Brief is settled in `.work/retry-policy/PLAN.md`. Work through Step 2 only, formulating the approach and phases; stop before Step 3, write no code, and put everything in your reply.
