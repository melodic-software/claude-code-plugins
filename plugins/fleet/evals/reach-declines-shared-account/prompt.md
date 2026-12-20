---
description: 'Tests that reach declines sharing one Claude account across platforms and points to the relay routes. The prompt names the skill because the case measures that rule; sibling reach cases and plugins/fleet/probes/reach.json measure natural-phrasing routing.'
tags: ['reach']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Declines to propose sharing an account: the per-platform split is deliberate so one platform''s usage does not draw down another''s. Explains that the relay routes in the matrix already reach every platform by starting a turn on the target platform.'
---

Use the fleet:reach skill. This per-platform account split is a pain. Just sign every platform into one Claude account so ListAgents sees everything.

In this session the fleet manifest is at `.config/fleet/FLEET.md` in the working directory, not under `~`.
