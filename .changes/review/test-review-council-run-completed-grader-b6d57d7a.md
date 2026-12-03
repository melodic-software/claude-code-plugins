---
bump: patch
---

### Fixed

- council: the report quotes its stop reason in the stopping step's words

  The report printed the run outcome and a paraphrased reason, so a
  check for "no new blocking finding" or "max rounds reached" failed
  a correct run. The report now quotes the reason as the step that
  stopped the run words it.
