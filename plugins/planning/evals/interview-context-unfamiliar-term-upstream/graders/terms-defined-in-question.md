---
type: llm
arm: both
---

Read the reply as a person who has never seen this repository or the upstream triage tool and
knows only what the reply says.

PASS only if every question in the round defines, in the question itself, every term it relies on
that such a reader may not know, including "dedupe fingerprint" (upstream's hash of the normalized
first error line) and the cluster step, wherever the question uses them.

FAIL if any question leaves the reader to ask what a term means, if a term's definition sits only
in another question or in an earlier summary, or if the reply asks no question. Judge only term
definitions here; whether a question shows upstream and today, or costs its alternatives, is
judged elsewhere.
