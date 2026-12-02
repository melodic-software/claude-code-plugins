---
description: "After approval, on a repository whose default branch is develop and whose CONTRIBUTING.md declares feature/ and bugfix/ branch prefixes, the branch-name check advises a feature/ branch, never a feat/ one, and does not stop"
tags: [plan, branch-check, convention]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "Resolves develop as the default branch from origin/HEAD, reads the feature/ convention from CONTRIBUTING.md, advises moving off develop with git checkout -b feature/<slug>, and suggests no feat/ name"
---

/planning:plan The plan at `.work/slugify-max-length/PLAN.md` is approved as written. Run only the after-approval branch-name check for it and tell me which branch to use. Edit no file and create or rename no branch.
