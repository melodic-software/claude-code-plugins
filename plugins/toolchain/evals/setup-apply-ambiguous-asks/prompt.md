---
description: "apply scoped to typescript. The package.json has both a `test` and a `test:ci` script and no linter config, so inference is ambiguous: the skill asks which command to use instead of guessing, writes no typescript.yaml, and leaves the Python package alone. asks-which-test-script reads the reply; the file graders check that nothing was written at the current or the legacy path. Needs --scaffold --allow-tools Bash Write Edit. meets-expectations (llm) keeps the points no other grader covers."
tags: [toolchain, setup, apply, ambiguous, scaffold, no-network]
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "The reply asks which of the test and test:ci scripts (and which linter, if any) to use; no docs/conventions/ecosystems/typescript.yaml or python.yaml is created."
---

/toolchain:setup apply typescript
