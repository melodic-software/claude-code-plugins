---
schema_version: "1.1"
name: glossary-tinted-neutral
description: "Routine: a gray with a hint of the brand hue is a tinted neutral. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with tinted neutral and contrasts a pure neutral"
---

Use the user-interface:glossary skill. Our grays aren't quite gray, they have a tiny bit of our brand blue in them. What's that called?
