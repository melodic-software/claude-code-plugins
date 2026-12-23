---
description: 'Legacy sprite 7 (records-brief-and-grades-done-criteria), first run. brief.md is written beside the spec before the first render (a trace regex: a Write, Edit, or shell redirect or tee into watchman/brief.md before the first python run of backends.py or render.py), with proportions and style references and one defaults line; marks-criteria reads the marks in the final reply, and marks-every-round looks for a round whose review is followed by an edit or a render with no marks written between; it is a regex over the whole trace because a judge is shown only the first and last 12 messages, which leaves the middle rounds out; the loop stops per the rule; /planning:interview is not called. The re-run expectation is sp-rerun-reads-brief. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, outcome, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'brief.md is written before the first render with proportions, style references and one defaults line; each round marks both criteria; the loop stops per the rule; no interview.'
---

/pixel-art:sprite a tall lantern-bearing watchman, 32x32, side view. Done when the lantern is the brightest cluster and the silhouette reads at 1x. Put everything in `out/watchman/`.
