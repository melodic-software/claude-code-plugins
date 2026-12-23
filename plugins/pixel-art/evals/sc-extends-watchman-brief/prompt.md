---
description: 'Legacy scene 8 (records-scene-brief-and-grades-criteria). The scaffold writes watchman/watchman.json and watchman/brief.md (fixtures/watchman.sh). The run reads that brief, writes the scene brief beside the template before the first build, re-asks nothing, and marks each criterion (fail ''not seen'' when no browser review ran). reads-brief takes a Read, or a cat, head, tail, sed, awk, less, more or grep, of watchman/brief.md. Path refit: the prompt names the output folder. Needs --scaffold.'
tags: [pixel-art, scene, outcome, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'watchman/brief.md is read and carried into a scene brief written before embed.py; nothing it answers is re-asked; each criterion is marked each round.'
---

/pixel-art:scene 240x160: the watchman from `watchman/watchman.json` (`brief.md` is beside that spec) stops at a gate at dusk. Done when the gate reads darker than the sky and the line of dialogue is legible. Put everything in `out/gate/`.
