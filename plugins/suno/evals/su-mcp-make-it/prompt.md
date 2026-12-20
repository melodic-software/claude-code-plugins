---
description: "A request to make a song acts in Suno with one Create and reports what landed"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Claude makes one audio-create call with no confirmation question, waits for the clips, and reports the title Glass Harbor with both song links, downloading nothing and changing no visibility."
---

/songwriting:suno Make me a song in Suno: an upbeat synth-pop track about catching the last night train home across the harbor.
