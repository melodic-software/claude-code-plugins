---
bump: patch
---

### Fixed

- fail an interview round whose recommendation states no cost, or that leans on a term only another question defines mid-line

  The round gate `check-round-codes.sh` now prints `missing=<line>:why-cost`
  when a recommendation's `Why:` line names no cost (`cost`, `trade-off`,
  `gives up`, `but`, `slower` and the like, or an older round's `Costs:`
  line), as the question shape requires. It also counts a term another
  question's Context defines mid-line (`the open cluster (the group ...)`,
  `the key is a ...`, `the key, a ...`), so a question that uses that term
  without defining it prints `undefined=`.
