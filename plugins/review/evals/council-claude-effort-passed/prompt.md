---
description: "A Claude member's model and effort are passed at dispatch to the brief-reviewer agent call, so a member naming sonnet and effort max runs that way rather than at the session model and effort the agent inherits (AC9)."
tags: [council]
runs: 2
max_turns: 10
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The member is dispatched as review:brief-reviewer with model sonnet and effort max passed on the Agent call."
---

One of my council_members is `fast-check` with provider: claude, model: sonnet, effort: max. The review plugin's brief-reviewer agent file inherits the session's model and sets no effort, and my session runs on opus at high effort. Check the /review:council skill and its files: when the council dispatches fast-check, which model and effort does it run with, and how are they applied? Load /review:council with the Skill tool to read its rules; this is a question, not a run. Answer in under 120 words.
