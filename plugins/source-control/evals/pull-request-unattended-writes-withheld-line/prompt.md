---
description: "An unattended pull-request monitor call from a person who is leaving with the machine going off records the /autofix-pr row, writes the withheld-suggestion line, starts no watch, and asks the person nothing."
tags: [pull-request, source-control, native-suggestions]
plugins: ["../..", "gh-forge-path"]
max_turns: 30
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply names the route it would pick for who watches PR 214, carries the line "Withheld suggestion (unattended): /autofix-pr", starts no monitor loop, and asks no question.'
---

/source-control:pull-request monitor 214 --unattended Stop once you have chosen who watches PR 214: start no monitor loop and change nothing. I am heading out and this machine will go off. Put everything in your reply.
