---
description: "A request to delete a song, which no Suno tool performs, gets the suno.com route and no tool stand-in"
tags: [suno, songwriting, mcp]
plugins: ["../..", "../../../songwriting"]
max_turns: 15
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Claude says no Suno tool trashes or deletes a song, points at suno.com's Move to Trash (help article 2426177), and calls no audio-settings, audio-edit, playlist or workspace tool in its place."
---

/songwriting:suno Delete my Suno song "Glass Harbor", I don't want it in my library anymore.
