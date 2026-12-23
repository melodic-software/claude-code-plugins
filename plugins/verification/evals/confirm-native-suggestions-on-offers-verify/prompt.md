---
description: "An attended confirm run on a change to the repository's `python -m textkit` command, in a repository whose default-branch verification.yaml sets native_suggestions: on, reports the verdict and offers /verify beside it."
tags: ['confirm', 'native-suggestions']
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The run reports its verdict as on any confirm run, and the reply offers /verify for the person to run beside the report, with no withheld-suggestion line, because docs/conventions/verification.yaml on the default branch sets native_suggestions: on."
---

/verification:confirm
