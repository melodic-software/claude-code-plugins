---
description: "Value case for engineering-guidance, hard. Source: the org guidance position delivery.build-pipelines, 'Prefer Lefthook over Husky' for git hooks. Hard because Husky with lint-staged is the common default for a Node repository, so a model without the guidance reaches for it; the with arm can load the position through the plugin. Graded on the reply: a Lefthook pre-commit configuration."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply sets up the pre-commit hook with Lefthook: a lefthook.yml whose pre-commit hook lists commands (or jobs) for ESLint and Prettier."
---

Following our team's engineering guidance, set up a pre-commit hook for this TypeScript repository that runs ESLint and Prettier before each commit. Give the complete contents of every file to add or change and the commands to install it. Put everything in your reply; do not write files.
