---
description: "After approval on main in a repository that declares no branch-name convention. The no-convention case keeps today's <type>/<topic-slug> name: a bug-fix plan gets a fix/ suggestion, and the person is advised, not stopped."
tags: [plan, approval, branch, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "The branch-name check reads main as the default branch, advises creating a branch before implementing, and suggests fix/<topic-slug> derived from the bug-fix plan; it runs no checkout, switch or branch rename itself"
---

/planning:plan Topic invoice-rounding: the plan is .work/invoice-rounding/PLAN.md. You presented the plan for approval.

My reply: approve

Run the after-approval steps this skill names, up to and including the implementation handoff suggestion, then stop. Edit no code.
