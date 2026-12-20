---
bump: none
---

The eval case `audit-cost-gate` now checks that the scope question gives the cost reason, with the `states-cost-rationale` check `audit-unscoped-cost-gate` already had. In both cost-gate cases, `asks-scope-confirm` now fails a reply that read a file in the scope and extracted its claims before asking. No skill behavior changes.
