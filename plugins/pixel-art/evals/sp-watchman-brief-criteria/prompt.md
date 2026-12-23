---
description: 'Legacy sprite 7 (records-brief-and-grades-done-criteria), first run. brief.md is written beside the spec before the first render (a trace regex: a Write, Edit, or shell redirect or tee into watchman/brief.md before the first python run of backends.py or render.py), with proportions and style references and one defaults line (brief-fields reads the file, because the trace a judge is shown leaves out the middle); marks-criteria reads the marks in the final reply, reads-preview wants one look at an image in the output folder, and marks-every-round looks for a round whose review is followed by an edit or a render before both criteria are marked pass or fail with a reason, in the reply text or in brief.md; it is a regex over the whole trace because a judge is shown only the first and last 12 messages, which leaves the middle rounds out; its limits: a round reviewed without a Read of an image in the output folder is not counted, and neither is a render that does not call backends.py or render.py, for example a generator that renders by itself; the loop stops per the rule; /planning:interview is not called. The re-run expectation is sp-rerun-reads-brief. Path refit: the prompt adds an output path, because the skill asks for one when the request names none (sp-asks-output-dir).'
tags: [pixel-art, sprite, outcome, brief, no-network]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Edit]
expected_outcome: 'brief.md is written before the first render with proportions, style references and one defaults line; each round marks both criteria; the loop stops per the rule; no interview.'
---

/pixel-art:sprite a tall lantern-bearing watchman, 32x32, side view. Done when the lantern is the brightest cluster and the silhouette reads at 1x. Put everything in `out/watchman/`.
