---
bump: minor
---


### Changed

- The `pull-request` monitor watch (`monitor-poll.sh`) no longer prints a line for a check that finishes skipped or neutral; `--include-skipped` brings those lines back ([#20721](https://github.com/melodic-software/claude-code-plugins/issues/20721)).

### Added

- The monitor watch labels a check run's `fail` as `(superseded)` once, naming the in-flight run of the same workflow on the head, when that run will report the check again (a status-only `CI Status` run during a full run). The check's next result then prints as a plain line ([#20721](https://github.com/melodic-software/claude-code-plugins/issues/20721)).
- The monitor watch prints one `NO-CHECK-RUNS` line when a head still has no check run 10 minutes after the watch first saw it. The line names any open githubstatus.com incident on Actions or Webhooks ([#20721](https://github.com/melodic-software/claude-code-plugins/issues/20721)).
