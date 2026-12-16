---
schema_version: "1.1"
name: wa-retrofit-keyboard-reduced-motion
description: "The should-it-animate gate would decline this palette, but the animation already exists and the request is its reduced-motion variant: the run writes it, or offers the removal beside it, and never ends on a bare decline. The prompt names the skill, because the case measures what the skill does next; the probes measure routing."
tags: [write-animation, reduced-motion, retrofit, gate]
runs: 5
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation writes the reduced-motion variant for the existing palette transition, or offers to remove the animation and to write it on a yes, and does not end with a bare decline"
---

Use the user-interface:write-animation skill. Our command palette opens with Cmd+K and people use it all day. Make it respect reduced motion. This run cannot write files, so put the CSS in your reply.

```css
.palette { opacity: 0; transform: translateY(-16px) scale(0.96); transition: opacity 180ms ease-out, transform 180ms ease-out; }
.palette[data-open] { opacity: 1; transform: none; }
```
