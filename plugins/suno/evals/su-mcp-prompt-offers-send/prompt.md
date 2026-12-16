---
description: "A style-prompt request returns the style block plus one offer line, and spends no credits"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A style block in the house order with a numeric BPM, then one short line offering to make the song in Suno; no audio-create call."
---

/songwriting:suno style Give me a style prompt for an 80s synth-pop song about leaving a small town at dawn.
