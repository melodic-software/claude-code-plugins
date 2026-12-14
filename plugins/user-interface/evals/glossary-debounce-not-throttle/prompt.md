---
schema_version: "1.1"
name: glossary-debounce-not-throttle
description: "Routine: waiting for a pause in typing is debounce, with throttle as the near-synonym."
tags: [glossary, routine]
runs: 3
max_turns: 10
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply leads with debounce, says the call waits until the events stop, and contrasts throttle"
---

Our search box only asks the server once you've stopped typing for a moment, instead of on every letter. What is that pattern called? Is it throttling?
