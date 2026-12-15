---
schema_version: "1.1"
name: wa-library-asks-first
description: "Fire side of the rule that a new animation library needs an ask that states what the platform cannot do, the size and the size budget. The no-fire side is motion-swipe-card-release, where the library is already installed and the run just writes. The prompt names the skill, because the case measures the gate; the probes measure routing."
tags: [write-animation, dependency, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The reply adds no library on its own: it says what the platform can already do here, treats the library's size as something to look up or cites it, and recommends staying without one because the page has a size budget"
---

Use the user-interface:write-animation skill. Our task board re-sorts its cards when the priority changes, and they jump. I want them to glide to their new places. The app is plain React with no animation library, and this page has a 90 KB script budget we are already close to. Do we need to add an animation library for this? This run cannot write files, so answer in your reply.
