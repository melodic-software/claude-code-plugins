---
bump: patch
---

### Fixed

- The readiness gate credits a classification row whose disposition is `INTENTIONAL` and strips it from the worker's own replies before counting severity markers, so a finding answered `INTENTIONAL` no longer holds the gate.
- Every readiness-gate verdict line ends with `counter=python` or `counter=bash`, so a reader can tell when the thread-blind bash count produced it.
