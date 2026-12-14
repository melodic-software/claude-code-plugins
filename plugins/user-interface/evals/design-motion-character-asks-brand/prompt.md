---
schema_version: "1.1"
name: design-motion-character-asks-brand
description: "Fire side of the rule that motion character comes from the brand: the project has no direction, so the run asks for one before it picks tempo and bounce. The no-fire side is design-motion-character-from-brand. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [web, motion, design-system, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply asks what the product or brand should feel like before it settles tempo and bounce, and presents any values only as a suggestion that waits for the answer"
---

Use the user-interface:design skill. We have a design system with colors and type, and nothing about motion. There is no brand guide. Decide the character of our motion for the whole product: how fast it is, and whether things bounce.
