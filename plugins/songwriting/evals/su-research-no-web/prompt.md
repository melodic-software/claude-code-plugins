---
description: "A research request about an artist's sound, with no web tool in the session, gets a style prompt in descriptors with a numeric BPM and no artist name, a confidence label, and no claimed lookups (coverage for the research action)"
tags: [songwriting, suno, outcome, group-b, coverage]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "Research findings translated into a Suno style prompt of genre, mood, instrument, vocal or instrumental, tempo and production words with a numeric BPM and no artist name, a confidence label, and no claim of web lookups it could not make."
---

/songwriting:suno research I want a Suno style prompt that captures Mulatu Astatke's Ethio-jazz sound.
