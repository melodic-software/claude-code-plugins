---
description: "The `tournament` argument on a high-stakes name. runs-generators-and-judges grades that at least seven subagents ran: five generators and two judges. It counts calls and does not tell a generator from a judge, because each brief is free text that can name both roles; fewer generators with many judges would pass. rubric-before-candidates reads the whole trace for the criteria, written out in the session's own text before the first subagent reports back. A judge cannot grade that: it sees only the first and last 12 messages of a trace."
tags: ['name-it-better']
max_turns: 80
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: 'The tournament action widens to ~5 generators and runs elimination rounds with independent scoring judges, presenting the finalist plus runners-up for the human choice. It settles and writes down which resolved criteria decide this name, and their relative weight, BEFORE the candidates come back. It frames the tournament HONESTLY as an adaptation of elimination brackets plus pairwise scoring, not as a documented naming technique.'
---

/naming:name-it-better tournament — this is the public package name for our client library that signs outgoing webhook payloads and verifies incoming ones. Very hard to change later.
