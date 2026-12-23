---
description: "The voices action spots style-prompt vocal descriptors that conflict with an active Voice and advises removing them (coverage for the voices action)"
tags: [songwriting, suno, outcome, group-b, coverage]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A diagnosis that the style prompt's vocal-identity descriptors (female, soprano, airy, breathy) conflict with the user's Voice, and advice to remove them while keeping genre and production words."
---

/songwriting:suno voices I made a Voice from my own singing (I'm a baritone). My style prompt says 'female soprano, airy, breathy vocals, dream pop' and the result sounds nothing like me. What's wrong?
