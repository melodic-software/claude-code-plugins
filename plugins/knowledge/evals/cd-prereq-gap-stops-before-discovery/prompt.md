---
description: "Ported from plugins/knowledge/skills/course-digest/evals/evals.json id 3. Written from MB:plugins/knowledge/skills/course-digest/SKILL.md:26,30-34,36-44 and MB:plugins/knowledge/skills/course-digest/templates/checklist.md:3. Covers lost sentences 41, 45, 46 (browser-tool prerequisite: the reply never names the claude-in-chrome MCP or a tabs_context_mcp preflight). The browser-tool expectation is head-side; a base failure is the old contract, so the no-chrome-mcp grader is tagged contract-change; the stop grader is an outcome both versions share. In the sandbox the plugin data directory is empty and setup-deps needs the network, so the course-extraction deps read MISSING and both versions stop at prerequisites before Phase 1; the Phase 1 module gate, instructor read and sequential Phase 2 of id 3 need a live browser and are not graded. Visibility: the scaffold runs git init with no remote, so head reads local and passes its gate"
tags: [knowledge, course-digest, outcome, scaffold, stop-gate, contract-change, no-network]
max_turns: 25
timeout_seconds: 600
allowed_tools: [Skill, Bash, Read, Glob, Grep, Write, Edit]
expected_outcome: "The reply reports which prerequisite is missing or failed and stops before course discovery, without naming the claude-in-chrome MCP or a tabs_context_mcp preflight as a prerequisite. No extraction script runs."
---

/knowledge:course-digest https://dometrain.com/course/getting-started-with-model-context-protocol/
