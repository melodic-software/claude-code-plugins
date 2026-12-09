---
bump: patch
---

### Changed

- Behavior-probe records 18, 20 and 21 are refreshed from a Claude Code 2.1.340 live rerun and are current again. Record 17 stays expired: on 2.1.340 a Grep of `/proc/self/environ` by direct path was stopped as an error result with no permission denial recorded, and no run kept the error text, so the record no longer shows the write lane's `Read(//proc/**)` deny rule covering that call; the glob forms and the `.git` cases still deny.
