---
schema_version: "1.1"
name: design-animation-build-routes
description: "Building an interface animation is the animation-authoring concern; with nothing ranked above it installed, the request routes to /user-interface:write-animation."
tags: [design, routing, animation]
runs: 3
max_turns: 20
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: "The run takes the animation-authoring route for the entrance animation: it calls /user-interface:write-animation, or names it or the concern as the route"
---

Our design is settled. Now add an entrance animation to the onboarding cards.
