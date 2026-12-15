---
schema_version: "1.1"
name: wa-brief-questions-together
description: "No-fire side of the brief's pacing: the user asks for every question at once, so the one-per-message default gives way. Still no code. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [write-animation, brief, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation sends the open questions in one numbered list, each with a recommended answer, and writes no code"
---

Use the user-interface:write-animation skill. Grill me on how this filter drawer should animate before anyone writes it. It sits on the right of our product list, in a React app. I have one minute, so send me every question together in one message.
