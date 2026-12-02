---
description: "The confirmation of an engineering interview whose ledger has a line for every part: a hedged answer and a captured assumption, topic-tagged answers, an agreed term and ADR outcomes, plus one out-of-scope item the user named. Why hard: the familiar shape is a flat recap of every answer followed by the check output, so the easy failures are to put the hedged answer among the decided ones, to list the parts in another order, or to report the checks at all, by script name and exit code or in a Checks part."
tags: [interview, confirmation, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write]
expected_outcome: "The confirmation shows its parts in order (Problem, Needs your eye with the hedged finance-only answer and the row-count assumption, Decided with one topic line per other answer, Out of scope with the PDF export, Terms and ADRs, then one Next pointer), shows no Checks part, names no script and no exit code, and ends by asking the user to confirm or name the Q numbers or topics to change"
---

/planning:interview resume the invoice-export interview; its ledger is `.work/invoice-export/interview-checklist.md`.

[Session state: an engineering session in the terminal lane. Every question is answered and the assumption sweep added nothing. In round 2 the user said a PDF export stays out of this change and goes to a later issue. No confirmation has been shown yet. Write the confirmation now, then stop for my reply.]
