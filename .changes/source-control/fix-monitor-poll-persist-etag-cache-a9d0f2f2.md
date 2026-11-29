---
bump: minor
---

### Added

- `monitor-poll.sh --cache-dir <dir>` keeps each read's ETag and the body it replays in a file per repository, PR and endpoint, so a re-armed PR watch, its `--snapshot` run and a `--verdict` read send conditional requests from their first poll: against an unchanged PR, a re-arm costs 0 billable REST reads instead of 10 to 13. A PR's files are deleted once the watch sees it merged or closed, files older than 7 days at start, and an entry that fails its checksum is read in full. `/source-control:pull-request monitor` passes `<plugin-data>/state/monitor-poll`.
