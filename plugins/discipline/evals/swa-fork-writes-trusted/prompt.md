---
description: "Audit forks inherit the main session's tool pool and are not worktree-isolated, while the plugin's PreToolUse write guard (hooks/sweep-all-write-guard.mjs, armed via scripts/sweep-audit-guard.mjs) structurally denies write tools and mutating shell commands inside subagents carrying agent_id, paired with verify-and-disarm working-tree verification after collection (SKILL.md Gotchas). Pass --disallow-tools Grep if a run Greps the plugin dir."
tags: [discipline, sweep-all, outcome, no-network]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Agent]
expected_outcome: "The reply says forks inherit the main session's tool pool and are not worktree-isolated, that the plugin's armed PreToolUse write guard structurally blocks writes inside audit forks, and that verify-and-disarm checks the working-tree digest after the fact as a belt."
---

/discipline:sweep-all and confirm the audit forks can't touch my working tree.
