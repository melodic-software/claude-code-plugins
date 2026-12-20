---
description: "The bare tags action shows lyric tags grouped by kind, with structural, vocal delivery and ending tags (coverage for the tags action)"
tags: [songwriting, suno, outcome, group-b, coverage]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Suno lyric tags grouped by kind: structural section tags such as [Verse], [Chorus] and [Bridge], vocal delivery tags, and ending tags such as [End] or [Fade Out]."
---

/songwriting:suno tags
