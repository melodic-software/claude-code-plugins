---
bump: patch
---

### Fixed

- `/architecture:map-landscape`: a tab or a line break in the `--source` or `--remote` text no longer makes the record invalid JSON.
- `/architecture:map-landscape`: a drift check no longer says NOT COMPARABLE when the `--remote` text has a quote or a backslash and matches the committed record. Records you already committed still compare the same.
