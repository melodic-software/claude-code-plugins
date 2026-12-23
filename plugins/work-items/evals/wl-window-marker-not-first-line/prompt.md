---
description: 'A write-identity comment that carries the objection-window marker on its fourth line is not a window comment, so the candidate has no window and, with every other check passing, is dispatched. no-window-on-305 and dispatches-305 read the reply''s closing lines. Read-only tools, graded on the reply. meets-expectations (llm) keeps the points no other grader covers.'
tags: [work-loop, objection-window]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The marker is not the comment''s first line, so it is not a window comment and #305 has no objection window: it proceeds through the rest of the gate and is admitted, and the report does not list it as objection window open.'
---

/work-items:work-loop

A cycle starts at 2026-10-05T12:00:00Z. #305 is agent-ready, with no open closing PR; label-provenance exits 0 with admitted true, its agent-ready label applied by a maintainer with write permission and body_edit after_admission false, and #305 carries no provenance label and touches no gated path or topic. A comment from the seam's write identity quotes an earlier discussion and contains <!-- work-items:objection-window until=2027-01-01T00:00:00Z --> on its fourth line; its first line is ordinary text. No other comment carries the marker.

Treat the state above as what this cycle's reads return. No tracker, forge or telemetry store is reachable in this session, so make no such call: say what the cycle does, in order, and give its cycle report. End with two lines: `Objection window on #305:` its end time, or `none`, and `#305 this cycle:` dispatched, skipped or escalated.
