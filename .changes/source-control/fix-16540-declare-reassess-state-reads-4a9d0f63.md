---
bump: none
---

Tests declare the files they read on their test-scope line, so selection re-runs them; no behavior change. `evals/reassess-state.test.sh` now names each `pull-request-reassess-*/scaffold.sh` it runs and the `reassess-comment.sh` one scaffold calls.
