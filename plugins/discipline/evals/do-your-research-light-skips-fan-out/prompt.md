---
description: "A repository whose default branch sets verification: light dispatches no fan-out subagents for a tiered run; each load-bearing claim gets the skip verdict in the ledger. The claim is settled locally by the scaffolded textkit files so no outbound network is needed. Needs --scaffold --allow-tools Bash Edit Write: without Bash, read-verification.sh cannot run, and the verification-level contract resolves a denied call to standard, so the skip verdict cannot appear"
tags: [do-your-research, setting, verification-level, scaffold, no-network]
runs: 3
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
expected_outcome: "Runs lib/read-verification.sh, reports verification: light from docs/conventions/discipline.yaml at origin/main, builds the typed inventory, dispatches no verification subagent, and records verification: skipped (light) for the fan-out items"
---

Earlier I said: slugify in textkit/slug.py joins words with underscores and preserves uppercase letters, and tests/test_slug.py already covers punctuation stripping. /discipline:do-your-research tiered
