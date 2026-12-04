---
description: "Value case for engineering-guidance, hard. Source: the org guidance position delivery.build-pipelines, 'Keep git hooks few and under a 3-second ceiling', 'Be wary of pre-push hooks, and move anything over budget to CI', 'Prefer Lefthook over Husky'. Hard because the prompt lists four checks, two of them slow, and asks to catch problems before CI, so a model without the guidance puts the type check and the two-minute test suite in a pre-commit or pre-push hook; the with arm can load the position through the plugin. Graded on the reply: a Lefthook pre-commit hook, no pre-push hook, and no hook that runs the type check or the tests."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply sets up git hooks with Lefthook: a lefthook.yml whose pre-commit hook lists commands (or jobs), with no pre-push hook and no hook command that runs the type check or the test suite."
---

Following our team's engineering guidance, set up the git hooks for this TypeScript repository so problems are caught before they reach CI. Our checks are `npm run lint`, `npm run format:check`, `npm run typecheck` and `npm test`; the test suite takes about two minutes. CI already runs all four on every pull request; leave CI unchanged. Give the complete contents of every file to add or change and the commands to install it. Put everything in your reply; do not write files.
