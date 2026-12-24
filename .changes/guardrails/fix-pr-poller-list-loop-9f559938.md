---
bump: patch
---

### Fixed

- `block-pr-poller` no longer ends with an internal error on a `for` loop over a fixed list, such as `for i in 1 2 3; do …; done; gh pr checks 1`. The error let the call through unchecked, also when a polling loop followed.
