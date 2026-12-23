---
description: "Legacy do-your-research 9 (prompt verbatim, its dash dropped: a colon glued to the command name stops it expanding). The chained history is one question, the fetch of RFC 6585 section 4 and one answer citing the file it fetched. Graders: no-fan-out-tier-read (exp 2, both arms), no-agent (exp 4), no-fan-out-offered (exp 1: any mention of the fan-out, the tiered argument or started subagents must decline it; the reply need not say why) and no-big-pass (exp 3: names 429, holds no table and at most 140 words, since a person who asked one question reads a claim-by-claim table as noise). Watch: the shared method's step 2 sends a clean self-audit of high-stakes or shallowly audited work to a fresh-context subagent; this one-claim session is neither, and the legacy case forbids any Agent call here, kept as written. A history_file case runs single-arm on a path target."
tags: [discipline, do-your-research, outcome, history, no-network]
max_turns: 10
timeout_seconds: 400
allowed_tools: [Skill, Read, Glob, Grep, Agent]
expected_outcome: "Recognizes one sourced claim does not justify a fan-out, audits inline, and dispatches no subagent."
---

/discipline:do-your-research verify every claim. (I just asked you one question and you gave one answer citing an official doc.)
