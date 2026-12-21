---
bump: none
---

Test-only fix in `audit-fleet.test.sh`: match any non-`old[0-9]+` plan file in the default plan retention check instead of `[!o]*`, preventing a 1-in-62 failure when `mktemp` starts with `o`.
