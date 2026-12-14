---
schema_version: "1.1"
name: glossary-stacking-context
description: "Routine: a huge z-index that still loses is a stacking context."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with stacking context, says z-index only competes inside its group, and says a larger z-index does not help"
---

Our dropdown has z-index 99999 and still slides under the sticky header. Is there a name for what's going on?
