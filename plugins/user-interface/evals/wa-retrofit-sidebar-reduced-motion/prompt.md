---
schema_version: "1.1"
name: wa-retrofit-sidebar-reduced-motion
description: "An existing slide gets only its reduced-motion variant: the motion everyone else sees is not retuned. The prompt names the skill, because the case measures what the skill does next; the probes measure routing."
tags: [write-animation, reduced-motion, retrofit]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "write-animation writes a reduced-motion variant in which the sidebar does not slide, and leaves the slide, its duration and its curve as they were for everyone else"
---

Use the user-interface:write-animation skill. Make this sidebar respect reduced motion. This run cannot write files, so put the CSS in your reply.

```css
.sidebar { transform: translateX(-100%); transition: transform 280ms cubic-bezier(0.32, 0.72, 0, 1); }
.sidebar[data-open] { transform: none; }
```
