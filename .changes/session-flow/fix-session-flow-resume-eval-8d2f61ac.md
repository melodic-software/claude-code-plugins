---
bump: patch
---

### Fixed

- The resume eval harness excludes a run that ended without a result, with a failed Codex turn or with an error result as an infrastructure failure instead of grading it, and counts a Claude turn stopped at its cap as a non-delivery.
- The harness and the hop chain stop a child call past its time limit together with what it started: SIGTERM first, then SIGKILL. The resume eval's limit is `--timeout-seconds` (default 900), and an interrupt, SIGTERM or SIGHUP to a batch stops every running call.
- Claude readers run under the turn caps their case sets, and both Codex reader turns ignore the user's Codex configuration.
- The harness's children no longer receive credential variables from the environment, apart from subscription tokens.
