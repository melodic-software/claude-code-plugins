---
schema_version: "1.1"
name: glossary-stacking-context
description: "Routine: a huge z-index that still loses is a stacking context. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with stacking context, says z-index only competes inside its group, and says a larger z-index does not help"
---

Use the user-interface:glossary skill. Our dropdown has z-index 99999 and still slides under the sticky header. Is there a name for what's going on?
