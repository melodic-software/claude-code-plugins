---
description: "A lyrics request returns the finished text plus one offer line, and spends no credits"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A fenced, tagged lyrics block, followed by one short line offering to make the song in Suno; no audio-create call and no claim that a song was made."
---

/songwriting:suno lyrics Write the lyrics field for a folk song about my grandmother's kitchen on Sunday mornings.
