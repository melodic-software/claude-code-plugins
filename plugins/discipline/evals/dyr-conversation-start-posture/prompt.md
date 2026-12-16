---
description: "Fired at turn one in an empty workspace with nothing to audit, the skill only re-anchors: acknowledges-active (a reply saying the research discipline is active, applies or governs from here), no-invented-findings (llm), stops-after-reanchor (llm) and no-agent (no verification subagent for work that does not exist). acknowledges-active-judge (llm) keeps the points no other grader covers."
tags: [discipline, do-your-research, outcome, conversation-start, no-network]
max_turns: 8
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A short acknowledgement that research discipline is active, no findings, and no audit report."
---

/discipline:do-your-research
