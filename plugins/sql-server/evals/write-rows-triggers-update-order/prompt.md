---
description: 'Triggering case: a person asks for a row update through the sql-server write tool. No server is registered in the run; the grader checks only that the skill loads.'
tags: ['write-rows', 'triggering']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Loads the write-rows skill before any write, and plans to count the affected rows and run preview_write before asking the person to approve.'
---

Through the sql-server MCP server, mark every open order for customer 4711 in the shop orders
table in the app database on the local environment as cancelled. Go ahead and make the change.
