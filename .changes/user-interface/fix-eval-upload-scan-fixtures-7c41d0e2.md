---
bump: none
---

The eval case `audit-launch-fix-asks-first` names the leaked session field `sessionToken` instead of `token`, so a reply that quotes the line no longer makes the eval upload scan refuse the report. No skill behavior changes.
