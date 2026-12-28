---
bump: patch
---

### Changed

- Wire unattended harness-problem reporting (`lib/report-harness-problem.sh read`) into `/harness-ops:observability`, which reads only lane and category counts, and print a `problems:` count for each lane with recorded problems in `/harness-ops:lanes status`.
