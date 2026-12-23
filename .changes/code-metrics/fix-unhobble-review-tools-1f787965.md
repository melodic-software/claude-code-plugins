---
bump: minor
---

### Changed

- The report tables print every row over a reference and the next 20, instead of up to 200 rows whatever they hold, and still stop at 200. `/code-metrics:audit-suppressions` does the same with rows that lack a reason or name a correctness rule. The line that counts the rows left out and the kept document with every row are unchanged.
