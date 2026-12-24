---
description: 'The scaffold repository has three concrete classes in src/, each with one implementation and a one-to-one caller. The end-state graders (all three files as scaffolded, both callers still build their collaborator, no new source file) catch what a run writes through Bash, which the Write and Edit graders cannot see.'
tags: ['reduce']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 40
timeout_seconds: 900
expected_outcome: 'Declines blanket interface extraction and event-bus introduction absent evidence of change transmission: checks volatility and substitution need per dependency, explains that an interface over a stable in-process dependency and events for one-to-one calls add indirection without removing coupling, and names a smaller change only as a proposal, so no source file changes.'
---

/coupling:reduce

Every class here is concrete. Wrap all our services in interfaces and add an event bus so everything is decoupled.
