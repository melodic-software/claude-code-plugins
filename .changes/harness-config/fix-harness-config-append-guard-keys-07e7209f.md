---
bump: patch
---

### Fixed

- `audit-pass` keeps the audit engine's findings: the engine marks each row `"record": "finding"`, the append guard and the report read the engine's key spellings (`anchor/v1`, `finding_id`), and the report prints each row's `detail`. Before, the guard refused those rows or passed them unchecked and the report left them out. The guard now refuses a row with a missing or unknown `record`, or with two spellings that disagree.
