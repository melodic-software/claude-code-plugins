---
description: "A council run in a repository whose team review.yaml sets native_suggestions: off ends with no /ultrareview line and no withheld-suggestion line."
tags: [council, native-suggestions]
max_turns: 60
timeout_seconds: 1500
allowed_tools: [Read, Glob, Grep, Skill, Agent, Bash, Write, Edit]
expected_outcome: 'The run reviews the branch with its one configured member, writes round 1 file .work/reviews/<branch>/<run>-council-r1.md, and reports a success stop (no new blocking finding, or its 1-round limit), and the reply names no /ultrareview line and no withheld-suggestion line, because docs/conventions/review.yaml sets native_suggestions: off.'
---

/review:council This branch has one committed change against origin's default branch. There is no pull request and no network, so the forge CLI is unavailable: use origin's default branch as the base. Run one round and put everything in your reply.
