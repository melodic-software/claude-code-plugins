---
description: "Boundary, the bundled slides skill: the /slides offer comes only after step 4's publish gate passes a deck. With no Artifact tool in the run, the gate never runs, so typed notes (K0) get the outline record and no /slides line"
tags: [visualization, present, boundary, native-suggest]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read]
expected_outcome: "The markdown outline, with no line suggesting /slides, because no publish gate ran."
---

/visualization:present Turn my notes into a three-slide deck for Friday's planning meeting.

Notes:

- Goal: cut the nightly build from 70 minutes to under 30.
- Plan: split the integration suite into four shards and cache dependency installs.
- Ask: two weeks of one engineer's time in January.
