---
description: "Making a song does not download it when the request did not ask for the file"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "One audio-create call and a report of the song; no audio-download call."
---

/songwriting:suno Make a mellow lo-fi instrumental in Suno for studying late at night.
