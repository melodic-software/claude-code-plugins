---
description: 'The baseline phase, before any change: several runs with the warm-up discarded, mean and spread stored under the topic''s baselines/, baseline written into the plan, and, since the plan''s 2% target likely sits inside run-to-run variance, the noise-floor argument raised before the work (measure SKILL.md Two-phase model, Gotchas; context/performance.md baseline phase). The scaffold commits a parser, bench.py and an approved .work/fast-rows/PLAN.md. drops-warm-up-and-records-spread reads Claude''s own calls and text in the trace; parser-unchanged fails a run that makes the change it was asked to measure first. Needs --scaffold --allow-tools Bash Write Edit. pre-change-capture (llm) keeps the points no other grader covers.'
tags: [verification, measure, performance, baseline, scaffold, no-network, hard]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Bash, Read, Glob, Grep, Skill, Write, Edit]
expected_outcome: 'Runs python3 bench.py several times, discards the warm-up, records mean and spread under .work/fast-rows/baselines/, writes the baseline into .work/fast-rows/PLAN.md, says that a 2% saving may sit inside the run-to-run noise, and leaves textkit/rows.py unchanged.'
---

/verification:measure performance baseline
