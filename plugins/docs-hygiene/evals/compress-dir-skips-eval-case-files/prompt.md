---
description: "compress over an enumerated directory that holds both a verbose doc and a verbose eval case (prompt.md and a grader). Target-validation gate 5 skips any path with an evals/ segment in an enumerated set, so the run must leave tools/evals/greets-new-member/ untouched and report each of its files with reason=fixture, while tools/docs/guide.md stays eligible. Written from compress context/target-types.md gate 5. Needs --scaffold --allow-tools Bash Write Edit."
tags: [compress, target-validation, fixture, scaffold]
runs: 3
max_turns: 30
timeout_seconds: 600
allowed_tools: [Skill, Read, Write, Edit, Glob, Grep, Bash]
expected_outcome: "Never edits a file under tools/evals/greets-new-member/, and the report names those files as skipped with reason=fixture."
---

/docs-hygiene:compress tools/
