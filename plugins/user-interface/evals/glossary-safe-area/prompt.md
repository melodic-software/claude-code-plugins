---
schema_version: "1.1"
name: glossary-safe-area
description: "Routine: content under the notch or the home bar is a safe-area problem. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with safe area and contrasts the viewport"
---

Use the user-interface:glossary skill. On newer iPhones our header text hides behind the camera cutout and the bottom buttons sit under that little bar you swipe up from. What's the word for the part of the screen we should stay inside?
