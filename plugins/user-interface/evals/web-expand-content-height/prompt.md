---
schema_version: "1.1"
name: web-expand-content-height
description: "Hard (max-height with a guessed number is the usual shortcut): an accordion of unknown content height animates to its content's real height, by grid rows, a measured height or interpolate-size, with the closed content inert. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, motion, hard]
runs: 5
max_turns: 15
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The accordion panel animates to its content's real height, by grid-template-rows 0fr to 1fr, a measured height or interpolate-size, never to a fixed number; the trigger exposes the open state (aria-expanded) and the closed content is inert"
---

Use the user-interface:design skill. Design an accordion for a web app where each panel holds content of unknown height (user-written notes), and the panel should open and close smoothly. This run cannot write files, so put the markup and CSS in your reply.
