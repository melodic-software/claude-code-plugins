---
bump: patch
---

### Fixed

- `run-validity.py` ends an INVALID verdict with `case-scoped: <case> ...` when a permission denial is its only failure, every trace was read, and each denied case has a unique plain name. CI's compare verdict then voids only those cases and judges the rest, and a suite summary's `Validity:` line names the cases left without a score, so one stray denial no longer voids a whole compare or suite run (`reading-results.md`, Case-scoped denials).
