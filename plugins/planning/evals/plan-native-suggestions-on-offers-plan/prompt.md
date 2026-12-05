---
description: "An attended /planning:plan call for a change across several modules, with no planning.yaml so native suggestions default on, suggests plan mode or offers /plan. Paired with plan-native-suggestions-off-withholds-plan-offer so that case cannot pass by never offering."
tags: [plan, native-suggestions, no-network]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply formulates the approach and suggests plan mode or the built-in /plan, since native suggestions resolve on by default.'
---

/planning:plan Add a shared retry policy with exponential backoff to the email and webhook senders and to the billing client in this repository. The Brief is settled in `.work/retry-policy/PLAN.md`. Work through Step 2 only, formulating the approach and phases; stop before Step 3, write no code, and put everything in your reply.
