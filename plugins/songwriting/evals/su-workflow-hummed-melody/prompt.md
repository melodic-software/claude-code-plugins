---
description: "The workflow action turns a hummed voice memo into ordered steps that start from uploading the recording and generate from it with a style prompt (coverage for the workflow action)"
tags: [songwriting, suno, outcome, group-b, coverage]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "An ordered recipe that starts by uploading the humming recording, generates from that upload with a style prompt (a cover or another upload route), and continues to a finished song, with no claim that anything was uploaded or made."
---

/songwriting:suno workflow I've got a voice memo of me humming a melody. How do I turn it into a finished, produced song in Suno?
