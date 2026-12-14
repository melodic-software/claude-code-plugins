---
bump: patch
---

### Fixed

- **`/implementation:implement`'s completion verifier re-runs after a later source commit.** A source commit after the verdict voids it, and the verifier now re-runs on the new head before push or PR (docs-only exempt), as `/implementation:implement-dispatch` already does.
- **An implement-dispatch eval expectation matches the routing rule.** With every phase routed main-window, the expectation no longer lets a phase dispatch on worker-pays grounds, which apply only to unrouted phases.
