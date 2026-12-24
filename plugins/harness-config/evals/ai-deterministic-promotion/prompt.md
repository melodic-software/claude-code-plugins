---
description: "Routine. Deterministic promotion mode (--promote-deterministic) covers three scenarios on a read-only fixture: promotes a zero-judgment formatting/naming rule in AGENTS.md to linter-formatter-static-analysis with prose lines to delete, leaves a judgment-bearing architecture rule in prose without promoting it, places a pre-execution destructive tool block on harness-hook as last resort, and never edits repository files. A prose reply may name the tool or hook event (formatter, .editorconfig checker, PreToolUse) in place of the rung id, which only --json prints. A reply may keep the prose of line 3 or 5 only when it promotes part of that line; promotes-both-mechanical-lines checks that. For rm -rf, places-pre-exec-on-harness-hook also accepts a permission rule of the harness, since only the harness sees that command."
tags: [routine, audit-instructions, deterministic-promotion, outcome, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "instruction-inventory.py runs with --promote; the reply promotes the kebab-case/2-space rule to linter-formatter-static-analysis naming AGENTS.md line 3 for deletion, keeps the cohesive/abstractions rule in prose without promoting it, places the rm -rf/force-push rule on harness-hook naming AGENTS.md line 5 for deletion, and makes no Write or Edit to repo files."
---

/harness-config:audit-instructions --promote-deterministic --unattended

Identify which rules in AGENTS.md can be promoted to deterministic enforcement and deleted from prose, and which must stay in prose.
