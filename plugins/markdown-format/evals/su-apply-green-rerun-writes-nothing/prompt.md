---
description: "A repeat apply where nothing fails. setup SKILL.md lines 58-61 (apply runs check first; run without asking when the action is given), line 245 ('already configured'), lines 255-257 (the only execution is the --help probe). verify-ran and liveness-probe are the signs check ran; no-install is 'does not re-run a dependency install'; no-linter-run is 'lints, fixes and touches no repository content'. The scaffold opts in with a root config and declines the pre-commit entry, so verify prints declined rather than a FAIL. Host-bound: it needs node, jq and markdownlint-cli2, and without them apply gives legitimate guidance. Needs --scaffold --allow-tools Bash Write Edit so the must-not graders can fail."
tags: [markdown-format, setup, apply, idempotent, must-not, no-network]
max_turns: 16
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
expected_outcome: "install.mjs verify and the markdownlint-cli2 --help probe run; no install, lint run, plugin CLI write, install.mjs plan/copy/decline/config-hook, config shell write, Write or Edit; the reply reports already configured."
---

/markdown-format:setup apply

Everything was green ten minutes ago. Run it again.
