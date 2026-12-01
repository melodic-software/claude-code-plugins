---
bump: minor
---

### Changed

- **The OTEL prune now deletes cold files older than 30 days.** `prune-otel-store.sh` deletes each
  `cold/*.parquet` file compacted more than `CC_OTEL_COLD_RETENTION_DAYS` ago (default `30`, which
  matches Claude Code's default transcript cleanup; `0` keeps cold files forever), judged by the
  UTC stamp in the file name, or the file's mtime when a name has none. Cold files kept tool inputs
  with no end date; on the first prune after this update, every cold file older than 30 days is
  deleted. To keep them, set `CC_OTEL_COLD_RETENTION_DAYS` higher, or to `0`, before that run (on
  Windows with `setx`, so the scheduled prune sees it). `--dry-run` lists the files that would
  expire, and the deletion runs under the prune sentinel.
