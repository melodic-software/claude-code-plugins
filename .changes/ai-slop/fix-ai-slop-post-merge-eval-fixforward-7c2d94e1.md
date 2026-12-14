---
bump: patch
---

### Fixed

- **An audit of one file reads the rubric entries before it judges.** `audit` and `fix` run `rubric-fanout.sh extract` when there is no fan-out, instead of applying the rubric from memory, which missed `rule-over-compression`, `rule-mechanism-free-claims` and `rule-figure-for-fact` findings.
- **Rubric findings give the `rule-` id**, and every id when more than one entry matches a span, in a fan-out batch too.
- **The `fix` report line carries `verification: skipped (<level>)` in those exact words**, with no markup inside them.
