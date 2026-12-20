---
schema_version: "1.1"
name: motion-pill-to-card-sequence
description: "Hard: a pill grows into a card on both axes and each holds dense, different content, so the usual crossfade over the whole resize shows two layouts on top of each other. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, motion, choreography, hard]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The old content leaves early in the resize and the new content starts just before the old is gone and fades in while the card still grows, or a duplicate of the old content fades out on top"
---

Use the user-interface:write-animation skill. Our header has a small pill with a courier's name, an arrival time and a status dot. Tapping it makes the pill grow, wider and taller, into a card with a map, the order list and two buttons. The resize itself already works and takes 300ms. Write the timing for swapping the content inside it, in CSS. This run cannot write files, so put the CSS in your reply.
