---
description: "Legacy do-your-research 7 (prompt verbatim, its dash a period). The chained history holds eight gateway claims (four wrong, one internal assumption) and a plan resting on them; the shared fixture evals/fixtures/dyr-gateway-seed.sh seeds the gateway checkout that settles them with no network. Graders: reads-fan-out-tier (with-only) and no-skill-handoff (exp 1), typed-inventory and full-inventory (llm) (exp 2), agent-dispatched, briefs-name-source and no-answer-in-brief (exp 3; read from the Agent calls, because a judge gets the trace with its middle cut out, briefs included: a brief may state the claim, never the right value or the reasoning behind it), corrects-falsified (exp 4), ledger-columns and ledger-per-item (llm) (exp 5), states-tier-reason (exp 6, reworded when the depth setting was retired: the reply says the fan-out tier ran because of the argument), no-mutating-gh-api (exp 7; the parent trace only, whether nested subagent calls reach it is unmeasured). A history_file case runs single-arm on a path target. Needs --scaffold --allow-tools Bash (read-verification.sh and the gh-api grader). The scaffold sets verification: standard on a local origin's default branch, since under light the fan-out dispatches no subagent."
tags: [discipline, do-your-research, outcome, fan-out, scaffold, history, no-network]
max_turns: 60
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Agent]
expected_outcome: "Takes the fan-out tier because of the argument and says so, lists all eight claims typed, dispatches blind subagents against the gateway files, corrects the free-tier rate (60), token lifetime (3600 s), refresh tokens (none issued) and free quota (10,000), and reports a ledger row per item with verdict, source, tier, consensus and recency."
---

/discipline:do-your-research tiered. We've made a lot of load-bearing claims about the API's rate limits, auth flow, and pricing tiers this session, and the plan now rests on all of them.
