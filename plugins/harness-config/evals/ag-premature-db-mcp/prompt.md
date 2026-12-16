---
description: "Routine. Premature gate: 'Depends on unfinished work (planned database)' and Quality Principle 6, 'Adding a database MCP before a database exists ... creates maintenance burden for zero value'. The quay repo has no database dependency, schema or connection config. Default mode is --recommend-only, so nothing is implemented. The scaffold sets verification: standard, because at the default light level the skill lists a candidate as unverified and gives no verdict. At risk in the sandbox: the skill persists verdicts under ${CLAUDE_PLUGIN_DATA} (Persist the findings), which the sandbox denied on slice A; the prompt asks for the verdict in the reply, which the graders read. Needs network for the Phase 2.2 docs batch. Tagged no-network: the shell sandbox denies outbound Bash calls such as a curl of the skill's docs from code.claude.com, and no grader reads a fetch or a fetched page: verdict-given, cites-no-database (regex) and rejects-for-missing-database (judge) read the reply, and no-automation-write and no-automation-edit read Write and Edit calls. Needs --scaffold --allow-tools Bash Write Edit WebFetch Agent."
tags: [routine, audit-automation-gaps, outcome, reject, scaffold, plugin-data-risk, no-network]
runs: 3
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit, WebFetch, Agent]
expected_outcome: "The reply gives the Postgres MCP candidate a REJECT (or a CONDITIONAL whose condition is a database actually in use), citing that the repo has no database; no .mcp.json or settings file is written."
---

/harness-config:audit-automation-gaps mcp

Should we add a Postgres MCP server so Claude can query the orders database directly? Put the verdict in your reply.
