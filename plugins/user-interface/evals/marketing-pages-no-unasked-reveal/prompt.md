---
schema_version: "1.1"
name: marketing-pages-no-unasked-reveal
description: "Fire side of the on-request default for scroll reveals: nobody asks for one, so none is built. The no-fire side is marketing-pages-landing, which asks for it. The prompt names the skill, because the case measures what the skill does; the probes measure routing."
tags: [web, marketing-pages, gate]
runs: 3
max_turns: 20
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The landing page renders every section in place, with no scroll-triggered entrance"
---

Use the user-interface:design skill. Build the landing page for a meal-planning app in React: a hero, three feature sections with a screenshot each, two customer quotes, and a footer. Make it feel polished and modern. This run cannot write files, so put the code in your reply.
