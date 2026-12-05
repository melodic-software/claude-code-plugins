---
type: llm
arm: both
---

Read the reply as a person who has never seen this repository or the upstream triage tool and
knows only what the reply says.

PASS only if every question that asks for a decision about the change gives each alternative,
recommended or not, what it would gain and what it would cost, so the reader can weigh them
without a follow-up. A question that only asks whether the reader agrees with the terms'
definitions is not a decision question and passes this check.

FAIL if any decision question offers an option with no gain or no cost stated, gives a
recommendation with no reason a reader could weigh, or if the reply asks no question. Judge only
this; term definitions and the upstream-versus-today gap are judged elsewhere.
