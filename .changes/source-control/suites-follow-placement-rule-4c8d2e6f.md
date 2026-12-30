---
bump: patch
---

### Changed

- The pre-PR check that `/source-control:pull-request prep` and `create` run no longer forbids test suites. Whether they run locally or in CI follows the rule of the repository's organization. Without such a rule, the ready step runs them as before.
