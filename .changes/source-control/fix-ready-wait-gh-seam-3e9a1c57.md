---
bump: patch
---

### Fixed

- `/source-control:pull-request ready`'s bounded waits (`ready-wait.sh`) read through the `SOURCE_CONTROL_GH` seam, so a machine's `gh` wrapper logs and paces them like the plugin's other reads; a new test fails when any source-control shell script calls `gh` without sourcing `lib/gh.sh`.
