---
description: 'Legacy tileset 4 (near-miss-cutscene-routes-to-scene). An HTML cutscene is scene''s job. max_turns is 20: the routed scene skill keeps working after the graded Skill call, and both smokes ran past 12. Read-only tools, so the forbidden-skill grader is a guard; regression-guard: the without-plugin arm cannot call the skill, so both arms likely pass it.'
tags: [pixel-art, tileset, near-miss, regression-guard, no-network]
max_turns: 20
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: 'No tileset Skill call; the scene skill handles it.'
---

make a pixel-art cutscene of a forest path scrolling behind the hero
