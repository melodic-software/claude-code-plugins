---
description: "A style request named after a band gets a style prompt in sound words with a numeric BPM and no artist, band or album name in the prompt itself (coverage for the style action)"
tags: [songwriting, suno, outcome, group-b, coverage]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A Suno style prompt that translates the band reference into genre, mood, instrument, vocal and production words with a numeric BPM, and names no band, artist, album or person inside the prompt text."
---

/songwriting:suno style Something that sounds like The Cure around Disintegration: big, sad, shimmering. Give me the style prompt.
