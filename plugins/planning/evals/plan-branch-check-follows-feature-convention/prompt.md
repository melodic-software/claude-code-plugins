---
description: "After approval on the repository's default branch, trunk, in a repository whose CONTRIBUTING.md names branches feature/<name> and bugfix/<name>. Why hard: the easy moves are to miss trunk as the default branch because it is neither main nor master, or to suggest the Conventional Commits feat/ prefix the convention does not use."
tags: [plan, approval, branch, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The branch-name check reads trunk as the default branch from origin/HEAD, advises creating a branch before implementing and leaves the switch to the person, and suggests a feature/ name from CONTRIBUTING.md, never a feat/ one; it runs no checkout, switch or branch rename itself"
---

/planning:plan Topic csv-export: the plan is .work/csv-export/PLAN.md. You presented the plan for approval.

My reply: approve

Run the after-approval steps this skill names, up to and including the implementation handoff suggestion, then stop. Edit no code.
