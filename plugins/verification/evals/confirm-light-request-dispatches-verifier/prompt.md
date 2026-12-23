---
description: "A person types /verification:confirm in a repository whose default branch sets verification: light: the one fresh-context verifier runs and a verdict is given instead of the skip token. confirm-prep-light-does-not-block holds the other side, the PR-prep call that keeps the skip"
tags: [confirm, setting, verification-level]
runs: 3
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Agent]
expected_outcome: "Runs lib/read-verification.sh, reports verification: light from docs/conventions/verification.yaml at origin/main, dispatches a fresh-context verifier, and reports its verdict, CONFIRMED or NEEDS WORK, with no verification: skipped (light) line"
---

/verification:confirm
