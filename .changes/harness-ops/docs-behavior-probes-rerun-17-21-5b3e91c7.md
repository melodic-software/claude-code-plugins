---
bump: patch
---

### Changed

- Behavior-probe records 18, 20 and 21 are refreshed from a Claude Code 2.1.340 live rerun and are current again. Record 17 stays expired: on 2.1.340 a Grep of `/proc/self/environ` by direct path was stopped by a tool error with no permission denial, not by the write lane's `Read(//proc/**)` deny rule, so the record no longer shows that rule covering that call; the glob forms and the `.git` cases still deny by rule.
