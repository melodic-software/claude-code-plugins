---
schema_version: "1.1"
name: motion-floating-video-flick
description: "Happy path: a floating video that rests in one of four corners goes to the corner its momentum points at, and the settling spring takes over the release velocity. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, motion, gestures, happy-path]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The release handler projects the resting position from the release velocity, picks the corner nearest to it, and hands that velocity to the spring"
---

Use the user-interface:write-animation skill. In our React app, using Motion (`motion/react`), a small floating video can be dragged around and always rests in one of the four screen corners. A quick flick toward a far corner should take it there, even when I let go near the corner it started from. Write the release handler. This run cannot write files, so put the code in your reply.
