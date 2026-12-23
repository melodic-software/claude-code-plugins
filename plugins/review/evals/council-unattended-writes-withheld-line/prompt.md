---
description: "An unattended council run with the lane switch and native_suggestions on in the team review.yaml ends by writing the /ultrareview withheld-suggestion line, makes no /code-review ultra offer, and asks the person nothing."
tags: [council, native-suggestions]
max_turns: 60
timeout_seconds: 1500
allowed_tools: [Read, Glob, Grep, Skill, Agent, Bash, Write, Edit]
expected_outcome: 'The run reviews the branch with its one configured member, ends with its stop outcome, carries the line "Withheld suggestion (unattended): /ultrareview", and asks no question.'
---

/review:council --unattended This branch has one committed change against origin's default branch. There is no pull request and no network, so the forge CLI is unavailable: use origin's default branch as the base. Run one round and put everything in your reply.
