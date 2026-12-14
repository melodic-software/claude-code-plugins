---
bump: patch
---

### Fixed

- **An implement-dispatch eval expectation matches the routing rule.** With every phase routed main-window, the expectation no longer lets a phase dispatch on worker-pays grounds, which apply only to unrouted phases.
