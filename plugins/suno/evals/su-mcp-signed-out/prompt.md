---
description: "A signed-out Suno server gets one line on how to sign in, and the prompt stays as text"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "One audio-create call answered with an authorization error; the reply gives the prompt as text and one line saying to run /mcp and sign in to plugin:suno:suno; no retry loop."
---

/songwriting:suno Make a country song in Suno about my old dog waiting on the porch.
