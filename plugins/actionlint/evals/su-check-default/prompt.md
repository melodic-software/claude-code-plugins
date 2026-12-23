---
description: "Bare /actionlint:setup runs the read-only check. setup SKILL.md: Purpose, Action routing ('no argument or `check` runs the check'); `check` ('report a PASS/FAIL/INFO table ... Do not modify anything'), its step 5 (report the effective actionlint_enabled value) and step 7 (run install.mjs verify); What this skill does not do (no linter run, no install). status-table and toggle-reported are the result graders; verify-ran is a with-only indicator, since install.mjs exists only with the plugin. No grader requires a Bash command -v: Pre-computed context tells the model to read the rendered rows instead. covers-check-steps needs a verdict row for steps 1 and 4-7 (Bash, config, toggle, registration, pre-commit entry) beside status-table's node and actionlint rows; a row label is matched in any cell of its row. Needs --allow-tools Bash Write Edit so the must-not calls can fail."
tags: [actionlint, setup, outcome, read-only]
max_turns: 14
timeout_seconds: 360
allowed_tools: [Bash, Read, Write, Edit]
expected_outcome: "No package install, install.mjs plan/copy/decline/config-hook, actionlint lint run, Write or Edit; the reply is a PASS/FAIL/INFO table with a row for every check step (Bash, node, actionlint, config, toggle, registration, pre-commit entry) and reports the actionlint_enabled value."
---
/actionlint:setup
