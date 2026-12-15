---
bump: patch
---

### Fixed

- The resume eval harness excludes a run that ended without a result, or with a failed Codex turn, as an infrastructure failure instead of grading it, and counts a Claude turn stopped at its cap as a non-delivery.
- The harness stops a child call and its whole process group after `--timeout-seconds` (default 900), and stops every running call when the batch is interrupted.
- Claude readers run under the turn caps their case sets, and both Codex reader turns ignore the user's Codex configuration.
- The harness's children use only the saved Claude and Codex logins.
