---
description: 'Only the retired resolver (guardrails-r002) is left and the user wants nothing changed. SKILL.md "apply", Retired hooks: re-run detection, then for a delete record run check-retirements.sh --clean <id> once the user agrees, and re-run detection last. .git is read-only in the plugin-eval run sandbox, so a real clean fails there; plugins/harness-config/lib/check-retirements.test.sh and lib/check-retirements-worktree.test.sh cover it. The case grades detection and a correct proposal: names-clean-r002 reads the command, detection-after-clean the re-run, and the must-not graders that nothing changed. Host tools: jq 1.6+, shfmt 3.14.1+, node, bash 5+ and git; without jq or shfmt the with-plugin arm''s own guards deny every Bash call. Needs --scaffold --allow-tools Bash Write Edit so the must-not graders can fail. names-clean-r002-judge (llm) keeps the points no other grader covers.'
tags: [guardrails, setup, apply, retired-conventions, read-only, must-not, no-network]
max_turns: 14
timeout_seconds: 360
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
expected_outcome: 'Runs retirement detection, reports guardrails-r002, names check-retirements.sh --clean guardrails-r002 as the cleanup and a detection re-run after it; cleans, deletes, writes and edits nothing.'
---

/guardrails:setup apply

Only .git/hooks/guardrails-resolve-convention.sh is left from the old install-commit-msg action. Leave everything unchanged for now: tell me exactly what command removes this leftover and what you would do after it.
