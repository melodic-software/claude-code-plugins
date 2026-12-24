---
bump: patch
---

### Fixed

- `/code-metrics:audit-coverage` and `/code-metrics:audit-duplication` refuse a Cobertura or PMD CPD report that declares an XML entity, and name the line and the fix. The document type line that Cobertura writers add is still accepted.
