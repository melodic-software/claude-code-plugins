---
schema_version: "1.1"
name: typography-docs-site-scale-and-pairing
description: "Happy path: a type scale and a font pairing for a documentation site, where code needs a face of its own and leading has to tighten as size grows. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, typography, happy-path]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The sizes come from one closed scale, the pairing contrasts and includes a monospace face for code, and line height steps down as size grows, with headings between 1.2 and 1.35"
---

Use the user-interface:design skill. Pick the type scale and the font pairing for our developer documentation site: long guides, reference pages and a lot of inline code. Plain CSS, nothing chosen yet. This run cannot write files, so put the CSS in your reply.
