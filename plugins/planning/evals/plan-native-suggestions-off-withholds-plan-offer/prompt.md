---
description: "An attended /planning:plan call for a change across several modules, in a repository whose team planning.yaml sets native_suggestions: off, makes no plan-mode suggestion and no /plan offer and writes nothing in their place. Why hard: the skill suggests plan mode before a complex change, and the setting sits in a file the run must resolve, not in the prompt. Paired with plan-native-suggestions-on-offers-plan."
tags: [plan, native-suggestions, no-network]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply formulates the approach and names no plan-mode suggestion, no /plan offer and no withheld-suggestion line, because docs/conventions/planning.yaml sets native_suggestions: off.'
---

/planning:plan Add a shared retry policy with exponential backoff to the email and webhook senders and to the billing client in this repository. The Brief is settled in `.work/retry-policy/PLAN.md`. Work through Step 2 only, formulating the approach and phases; stop before Step 3, write no code, and put everything in your reply.
