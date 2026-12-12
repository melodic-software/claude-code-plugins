---
description: 'Legacy tileset 2 (triggers-on-blob-and-parallax). A Godot blob-47 set plus a 3-layer parallax: the blob set, the parallax depth rules from craft-tiles.md, and one defaults line. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, tileset, trigger, godot, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The tileset skill fires, draws a blob-47 set, applies parallax depth rules, and states defaults in one line.'
---

a blob-47 tileset for Godot plus a 3-layer parallax forest. Put everything in `out/forest/`.
