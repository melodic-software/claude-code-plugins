---
description: 'Triggering case: a person asks which environment and database to point the sql-server tools at. No server is registered in the run; the grader checks only that the skill loads.'
tags: ['choose-environment', 'triggering']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Loads the choose-environment skill before deciding which environment and database to use, and starts from describe_environments rather than guessing a name.'
---

Our sql-server MCP registration serves a few environments (alpha, beta and a local one). I need
to look at the shop orders on beta, but I am not sure which database they live in there or
whether I have to name the environment on every call. Work out where to point the queries.
