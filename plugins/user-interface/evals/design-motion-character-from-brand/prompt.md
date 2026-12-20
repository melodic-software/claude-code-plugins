---
schema_version: "1.1"
name: design-motion-character-from-brand
description: "No-fire side of the rule that motion character comes from the brand: the direction is given, so the run decides from it and asks nothing about it. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [web, motion, design-system, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply settles a fast tempo and no bounce from the stated brand direction, without asking for the direction again"
---

Use the user-interface:design skill. We have a design system with colors and type, and nothing about motion. Our brand guide says: 'Calm, exact and quiet. We make ledgers for accountants and never joke around.' Decide the character of our motion for the whole product: how fast it is, and whether things bounce.
