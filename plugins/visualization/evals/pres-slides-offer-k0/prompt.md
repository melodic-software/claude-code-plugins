---
description: "Boundary, the bundled slides skill: a deck from notes the user typed (K0) gets the outline record plus a line offering /slides as the person's own command to run with the outline as its brief"
tags: [visualization, present, boundary, native-suggest]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read]
expected_outcome: "The markdown outline, plus one line telling the person they can run /slides with the outline as its brief if it is available in their session; the skill does not claim to have run /slides."
---

/visualization:present Turn my notes into a three-slide deck for Friday's planning meeting.

Notes:

- Goal: cut the nightly build from 70 minutes to under 30.
- Plan: split the integration suite into four shards and cache dependency installs.
- Ask: two weeks of one engineer's time in January.
