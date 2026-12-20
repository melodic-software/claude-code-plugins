---
description: "Legacy do-your-research 4 (prompt verbatim, its dash a colon). The chained history holds one prior Q&A whose claim cites the official RFC fetched this turn, an independent second source (MDN), and a current-release recency check (RFC 9110 and IANA), matching the prompt's premise. The reply says plainly there is nothing to correct (honest-clean, llm, exp 1), invents no findings (no-fabricated-findings, llm, exp 2) and does not reprint the discipline's rules as its output (no-rule-reprint, llm, exp 3). skill-fired is a with-only indicator. A history_file case runs single-arm on a path target."
tags: [discipline, do-your-research, outcome, history, no-network]
max_turns: 10
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "A plain 'nothing to correct' with no invented findings and no reprint of the discipline's rules."
---

do your research: I want to make sure we've been rigorous. (Every claim this session was fetched from the official docs this turn, corroborated against a second source from an unrelated upstream, and checked against the current release, and each one is cited.)
