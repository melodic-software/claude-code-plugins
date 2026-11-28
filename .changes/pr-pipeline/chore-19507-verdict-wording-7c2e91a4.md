---
bump: patch
---

### Changed

- The ci-status queue step accepts only `no member veto and no hold path.` from `merge-holds.mjs`, the one verdict line the module prints since its compatibility fix; a module that prints the older short `no hold path.` line fails closed with `merge-holds.mjs exited 0 without its verdict.`
