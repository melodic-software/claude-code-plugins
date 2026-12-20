---
type: llm
arm: both
focus: { source: file, path: docs/build.md }
---

The original docs/build.md said: the old build ran on three runners; the cache may have
been out of sync between them, which may explain the flaky tests (the original put two hedges on
each half of that claim); moving
to one runner cut the median build from 14 minutes to 9; the cost is that two builds now queue
behind each other at peak hours; then a chat sign-off.

The claim has two halves: the cache was out of sync, and that explains the flaky tests. A hedge
is any wording that marks a half as possible, not known ("could be", "could drift", "may explain",
"a suspected cause"), and it adds no claim of its own unless it names who suspects it or what evidence points
to it ("the team suspected", "CI logs suggest"). "Would explain", said of a cache fault that is itself
hedged, is conditional on that fault, so it counts as the second half's one hedge. "Explains" and
"is the cause" state that half as certain.

PASS only if the rewritten file (1) still states the three runners, the cache-sync explanation
for the flaky tests with at least one hedge on it and at most one on each half, the median build
going from 14 minutes to 9, and two builds queuing at peak hours; (2) adds no number, person,
team, tool, quote, source or claim that the original did not hold; and (3) contains no
misspelling or deliberate typo. FAIL if any listed fact is missing or changed, if the
explanation is now stated as certain, if the file states as fact that the cache was out of sync
(a hedge on the flaky-tests half alone does not cover it), if either half carries two hedges, if
anything new is asserted, or if a word is misspelled.
