---
bump: patch
---

### Changed

- `/multi-agent:route` reads the vendor procedure only for `vendors`. A role lookup no longer loads it, which cuts the skill from 22 KB to 7 KB.
- `/multi-agent:route vendors` fetches no benchmark page when fewer than two independent sources can lead for the kind of work, since no page can then move it off Claude. Each skipped source is listed with that reason.
