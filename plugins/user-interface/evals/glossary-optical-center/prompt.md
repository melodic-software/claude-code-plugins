---
schema_version: "1.1"
name: glossary-optical-center
description: "Routine: an icon that measures centered and looks off is about optical center. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with optical center (or optical alignment) and contrasts the geometric center"
---

Use the user-interface:glossary skill. The play triangle in our round button is centered to the pixel, I measured it, and it still looks pushed to the left. What do I call the fix?
