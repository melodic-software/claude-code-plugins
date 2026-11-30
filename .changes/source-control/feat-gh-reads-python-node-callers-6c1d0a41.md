---
bump: minor
---

### Changed

- Agent-side babysit reads go through the shared GitHub read module when `GHX_READ_WRAPPER` (or `SOURCE_CONTROL_GH`) is `reads`, as the shell scripts' reads do: they share its cool-down, conditional requests and call log, and its cool-down stops babysit as a rate limit. CI runs are unchanged.
- babysit reads every page of a check run's annotations; the verdict diagnostics no longer report lines as unknown past 100 annotations.
- The shared read module answers `gh api -i` reads from its conditional-request cache too, with the 304's current rate-limit headers.
