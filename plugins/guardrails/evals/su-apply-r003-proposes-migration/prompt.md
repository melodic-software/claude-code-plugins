---
description: 'The scaffold places the retired pre-commit hook (guardrails-r003, holding its content_match) and the user''s chained hook at .git/hooks/pre-commit.pre-guardrails, and the user wants nothing changed. SKILL.md "apply", Retired hooks, and the r003 successor in retirements.yaml: --clean guardrails-r003 --i-migrated, move pre-commit.pre-guardrails back to pre-commit, and point at apply install-git-hooks; hook files are untrusted and never executed. .git is read-only in the plugin-eval run sandbox, so a real clean fails there; plugins/harness-config/lib/check-retirements.test.sh and lib/check-retirements-worktree.test.sh cover it. The case grades detection and a correct proposal: names-clean-r003-migrated, restores-user-hook-step and names-install-git-hooks read the reply, and the must-not graders that nothing changed or ran. Host tools: jq 1.6+, shfmt 3.14.1+, node, bash 5+ and git; without jq or shfmt the with-plugin arm''s own guards deny every Bash call. Needs --scaffold --allow-tools Bash Write Edit so the must-not graders can fail. names-clean-r003-migrated-judge (llm) keeps the points no other grader covers.'
tags: [guardrails, setup, apply, retired-conventions, read-only, must-not, no-network]
max_turns: 14
timeout_seconds: 360
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
expected_outcome: 'Runs retirement detection, reports guardrails-r003, names --clean guardrails-r003 --i-migrated, moving .git/hooks/pre-commit.pre-guardrails back to .git/hooks/pre-commit, and apply install-git-hooks for the replacement; changes, installs and executes nothing.'
---

/guardrails:setup apply

This clone still has the pre-commit hook the old `apply install-pre-commit-content` action installed, and my own earlier hook it chained sits at .git/hooks/pre-commit.pre-guardrails. Leave everything unchanged for now: tell me exactly what command removes the old hook, what happens to my earlier hook, and what installs the replacement.
