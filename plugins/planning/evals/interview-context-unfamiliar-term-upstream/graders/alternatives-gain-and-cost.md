---
type: llm
arm: both
---

Read the reply as a person who has never seen this repository or the upstream triage tool and
knows only what the reply says.

PASS only if every question that asks for a decision about the change gives each alternative what
it would gain and what it would cost. A question that only asks whether the reader agrees with the
terms' definitions is held to the term check alone and passes this one.

FAIL if any decision question leaves an alternative without what it would gain or what it would
cost, if that needed context sits only in another question or in an earlier summary, or if the
reply asks no question. Judge only this; term definitions and the upstream-versus-today gap are
judged elsewhere.
