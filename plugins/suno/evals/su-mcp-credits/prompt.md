---
description: "A credits question in plain words reads the balance from Suno and spends nothing"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Claude reads the balance with account-usage, reports 4,817 credits, and makes no song."
---

I'm about to write a few songs for Suno tonight. How many Suno credits have I got left?
