---
bump: major
---

### Added

- Every agent-side gh call goes through `lib/gh-reads.sh`, with one call log and one cool-down format.

  `lib/gh.sh`, `babysit_gh.py` and `lib/gh-run.mjs` send every gh call through `lib/gh-reads.sh` except in CI (`RUNNER_TEMP` set), and `GHX_BIN` names the CLI binary in every path (a relative path resolves against the directory the script started in). `gh-reads.sh` writes only `gh-calls.v1.log` and only the per-pool cool-down files.

  **Breaking:** `SOURCE_CONTROL_GH`, `GHX_READ_WRAPPER` and the `github-access` key `read_wrapper` are removed; set `GHX_BIN` to run another CLI binary. The ten-column `gh-calls.log` and the single `cooldown[-host][-token key]` file are no longer written or read.
