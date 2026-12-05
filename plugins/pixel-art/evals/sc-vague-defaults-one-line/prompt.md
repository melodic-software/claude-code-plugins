---
description: 'Legacy scene 9 (vague-scene-brief-defaults-beats-in-one-line). A bare request fires scene, states defaulted resolution, cast and beats in one line, writes the scene brief before the first build, and asks no list of questions. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, scene, trigger, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'The scene skill fires, states defaulted resolution, cast and beats in one line, writes brief.md before embed.py, and asks no list of questions.'
---

make a pixel scene. Put everything in `out/scene/`.
