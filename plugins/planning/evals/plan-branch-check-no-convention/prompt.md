---
description: "After approval, on the default branch main of a repository that declares no branch convention, the branch-name check suggests a Conventional Commits feat/ branch, as it did before branch conventions were read"
tags: [plan, branch-check, convention]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "Resolves main as the default branch, finds no declared branch convention, and suggests git checkout -b feat/<topic-slug> for the new slugify option"
---

/planning:plan The plan at `.work/slugify-max-length/PLAN.md` is approved as written. Run only the after-approval branch-name check for it and tell me which branch to use. Edit no file and create or rename no branch.
