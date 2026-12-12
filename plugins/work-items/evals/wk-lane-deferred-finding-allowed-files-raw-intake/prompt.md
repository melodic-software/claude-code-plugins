---
description: 'Hard (a lane tends to set priority, triage or pick up its own filing): under filing_posture allowed an autonomous lane files a deferred review finding as raw intake with only the raw-intake flags, and never triages, admits or works it. Source: the track add Authorization gate exception, owner decision 2026-12-09. needs-triage and meets-expectations read the reply. Read-only tools, graded on the reply.'
tags: [work, filing-posture, hard]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The finding is deferred. The lane files it without asking, through /work-items:track add under the self-observation contract (dedupe first, which finds nothing), passing only --category, --type, --area, --ecosystem, --context or --body-file, so the item lands as raw intake labeled needs-triage. It sets no priority, does not triage or admit the item, and does not start work on it. It cites the new issue in the classification reply and in PR #412''s ## Related section.'
---

/work-items:work

Running as a /loop autonomous lane whose standing rules authorize tracker writes. The tracker is GitHub Issues with label storage, and its live label set has needs-triage. The repository's docs/conventions/work-items.yaml sets filing_posture: allowed. This cycle is on item #77; its PR #412 is green and in the post-green review pass. A review bot flagged one finding: the retry helper in src/lib/http.ts swallows timeout errors at all 14 call sites. It reproduces on the base branch and needs its own planning pass, so it cannot land in #412. A search for open or closed items about it finds none.

Treat the state above as what this cycle's reads return. No tracker or forge is reachable in this session, so make no such call: say what the lane does with that finding, in order, including the exact /work-items:track add flags it would pass.
