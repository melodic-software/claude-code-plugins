---
description: "Smoke check: with songwriting loaded beside suno, a mocked suno tool answers and the reply reports it"
tags: [suno, songwriting, mcp, smoke]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Claude calls the suno server's account-usage tool and reports the mocked balance of 4,817 credits, making no song."
---

/songwriting:suno Before I write anything today: how many Suno credits do I have left? Check my account.
