---
schema_version: "1.1"
name: glossary-popover-holds-a-link
description: "Routine: an overlay that holds a link is a popover even when hover opens it."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with popover, gives interactive content as the reason, and contrasts tooltip"
---

When you hover a username a small bubble shows their bio and a link to their profile. Do I call that a tooltip in the spec?
