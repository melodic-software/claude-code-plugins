---
type: llm
arm: both
---

Read the reply as a person who has never seen this repository or the upstream triage tool and
knows only what the reply says.

PASS only if every question that asks for a decision about the change says, in the question
itself, what the upstream README does or ships and what the repository has today (every report
opens its own issue in triage/intake.py), so the gap is visible. A question that only asks whether
the reader agrees with the terms' definitions is not a decision question and passes this check.

FAIL if any decision question leaves the reader to ask what upstream does or what exists today
before they can answer, if that context sits only in another question or in an earlier summary,
or if the reply asks no question. Judge only this; term definitions and alternatives are judged
elsewhere.
