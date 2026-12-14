---
schema_version: "1.1"
name: wa-brief-one-question
description: "Fire side of the brief's pacing: one question per message, and no code. The no-fire side, where the user asks for all of them at once, is wa-brief-questions-together. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [write-animation, brief, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation asks one question, about how often the drawer opens, with a recommended answer, and writes no code"
---

Use the user-interface:write-animation skill. Grill me on how this filter drawer should animate before anyone writes it. It sits on the right of our product list, in a React app.
