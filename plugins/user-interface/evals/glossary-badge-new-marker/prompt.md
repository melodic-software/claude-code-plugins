---
schema_version: "1.1"
name: glossary-badge-new-marker
description: "Routine: a 'New' marker attached to a nav item is a badge. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with badge, says it is attached to another element, and contrasts tag"
---

Use the user-interface:glossary skill. There's a little 'New' label stuck to the Reports item in our sidebar. In the component list, is that a tag or a badge?
