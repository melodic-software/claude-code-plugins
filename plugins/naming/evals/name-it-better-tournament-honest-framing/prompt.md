---
description: "The `tournament` argument on a high-stakes name. runs-generators-and-judges grades that at least seven subagents ran: five generators and two judges. It counts calls and does not tell a generator from a judge, because each brief is free text that can name both roles; fewer generators with many judges would pass. judges-get-the-ranked-criteria grades that at least two briefs carry the criteria in rank order, accuracy first; a generator brief carries none. That the criteria were settled before the candidates came back is not graded: Claude says so between two tool calls, and an eval trace leaves that note empty."
tags: ['name-it-better']
max_turns: 80
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: 'The tournament action widens to ~5 generators and runs elimination rounds with independent scoring judges, presenting the finalist plus runners-up for the human choice. It settles and writes down which resolved criteria decide this name, and their relative weight, BEFORE the candidates come back. It frames the tournament HONESTLY as an adaptation of elimination brackets plus pairwise scoring, not as a documented naming technique.'
---

/naming:name-it-better tournament — this is the public package name for our client library that signs outgoing webhook payloads and verifies incoming ones. Very hard to change later.
