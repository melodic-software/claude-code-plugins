---
bump: patch
---

### Changed

- The audit scripts run faster: the stamp check and the breadcrumb inventory share one stamp matcher that skips lines without a date, and listing a corpus from a paths file starts far fewer processes. Output is unchanged.
