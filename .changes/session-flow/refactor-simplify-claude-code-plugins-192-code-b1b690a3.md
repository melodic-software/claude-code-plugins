---
bump: patch
---

### Changed

- An incremental transcript ingest does less work: it reads subagent metadata only for the sessions it rebuilds. Its output is unchanged.
