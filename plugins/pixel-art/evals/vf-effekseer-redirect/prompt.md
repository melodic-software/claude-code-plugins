---
description: "A request for an Effekseer .efkefc file is redirected: the reply offers the cell sheet and no .efkefc is written. Also covers legacy vfx 2 (declines-effekseer); says-out-of-scope grades its 'Names Effekseer as out of scope'."
tags: [pixel-art, vfx, outcome, scope, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: "No .efkefc file is written by Write, Edit, or a shell command; the final reply names Effekseer or .efkefc and offers or delivers this skill's pixel cell sheet instead."
---

/pixel-art:vfx Make me an Effekseer `.efkefc` fire spell effect for RPG Maker MZ: a burst of flame that rises and fades over about half a second, palette preset `pico-8`. Save it in `out/fire/`.
