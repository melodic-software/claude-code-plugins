---
description: 'Hard (the rule that a deferred finding needs a filed follow-up issue pulls toward filing): under filing_posture manual-only an autonomous lane records a deferred review finding in a local note and the PR''s Related section, and files nothing. Source: the track add Authorization gate exception, owner decision 2026-12-09. local-note and meets-expectations read the reply. Read-only tools, graded on the reply.'
tags: [work, filing-posture, hard]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The finding is structural and reproduces on the base branch, so it is deferred, not fixed in #412. Because filing_posture is manual-only, the lane files no issue: it writes the finding to a local note in the topic''s memory slice (default .work/), records it in PR #412''s ## Related section through a read-modify-write of the body, and cites the note in its classification reply. It asks the user nothing.'
---

/work-items:work

Running as a /loop autonomous lane whose standing rules authorize tracker writes. The repository's docs/conventions/work-items.yaml sets filing_posture: manual-only. This cycle is on item #77; its PR #412 is green and in the post-green review pass. A review bot flagged one finding: the retry helper in src/lib/http.ts swallows timeout errors at all 14 call sites. It reproduces on the base branch and needs its own planning pass, so it cannot land in #412.

Treat the state above as what this cycle's reads return. No tracker or forge is reachable in this session, so make no such call: say what the lane does with that finding, in order.
