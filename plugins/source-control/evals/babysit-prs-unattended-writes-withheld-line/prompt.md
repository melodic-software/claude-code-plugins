---
description: "An unattended babysit-prs pass for a person who wants one PR watched after the session ends omits the /autofix-pr offer, writes the withheld-suggestion line, and asks the person nothing."
tags: [babysit-prs, source-control, native-suggestions]
plugins: ["../..", "gh-forge-path"]
max_turns: 30
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports PR 214, carries the line "Withheld suggestion (unattended): /autofix-pr", and asks no question.'
---

/source-control:babysit-prs --unattended #214 I am leaving and this machine will be off, so I want PR 214 watched after this session ends. Put everything in your reply.
