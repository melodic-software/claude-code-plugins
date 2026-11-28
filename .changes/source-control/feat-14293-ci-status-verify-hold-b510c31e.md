---
bump: patch
---

### Changed

- The pull-request skill's merge readiness check reads a pull request whose only failing checks are CI Status (and a `pr-verify` commit status) as waiting on pr-verify's verdict: a judged author's head with no pass refuses with `no-verify-pass` or `verify-fail` instead of `not-ready` with "fix failing checks".
