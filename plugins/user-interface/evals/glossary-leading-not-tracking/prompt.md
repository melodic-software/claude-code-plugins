---
schema_version: "1.1"
name: glossary-leading-not-tracking
description: "Routine: cramped lines are leading, not tracking. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with leading (line height), and contrasts tracking"
---

Use the user-interface:glossary skill. The lines of our help articles sit too close together, one right under the other. Do I ask for more tracking?
