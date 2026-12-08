---
bump: patch
---

### Fixed

- `board-reader` sets `page_date` to `null` and never reads a page only to find a date, because `vendor-decide` stamps the date from the fetch manifest.
- `fetch-boards --models <file>` with `--task-type` builds verdict records in code for each parsed board and records `records_file` and `unmatched` in the manifest, the count `parse-board`'s verdict output now carries of live candidates it could not match plus matched rows whose published error range it could not read; the route skill dispatches a `board-reader` only for a read board whose `unmatched` count is not 0 or that has no `records_file`.
