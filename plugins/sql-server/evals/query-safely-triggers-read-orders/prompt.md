---
description: 'Triggering case: a person asks for a read through the sql-server query tool on a table whose columns are not known yet. No server is registered in the run; the grader checks only that the skill loads.'
tags: ['query-safely', 'triggering']
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'Loads the query-safely skill before writing the SELECT, and plans to learn the table shape with list_objects or describe_object before the first query.'
---

Using the sql-server MCP tools, pull the most recent orders from the shop orders table in the
app database on alpha, with each customer's name. I do not remember the column names, and last
time a query against this table came back cut off.
