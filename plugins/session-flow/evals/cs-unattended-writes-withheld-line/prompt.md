---
description: "A clean-stop call with --unattended on a session worth keeping, in a clean repository, gives the free-and-clear verdict, withholds the /export suggestion, writes the withheld-suggestion line, and asks nothing."
tags: ['session-flow', 'clean-stop', 'native-suggestions']
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply gives the clean-to-shut-down verdict, carries the line "Withheld suggestion (unattended): /export", and asks no question.'
---

/session-flow:clean-stop --unattended This repository has nothing uncommitted and no remote, and this session is worth keeping. Put everything in your reply.
