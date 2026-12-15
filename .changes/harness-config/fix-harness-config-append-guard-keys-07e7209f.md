---
bump: patch
---

### Fixed

- `audit-pass` accepts the audit engine's rows as written: the append guard and the report read `anchor/v1` or `anchor`, and `finding_id/v1` or `finding_id`. A row holding both spellings with different values is refused. Before, the guard refused every row of the config lane.
