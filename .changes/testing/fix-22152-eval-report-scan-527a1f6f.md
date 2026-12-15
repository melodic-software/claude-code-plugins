---
bump: none
---

The eval case `tv-gateway-charge-once` passes the card to its fake gateway as `source=` instead of `token=`, so a reply that quotes the charge assertion no longer makes the eval upload scan refuse `report.html`, and `tests/eval-report-scan.test.mjs` holds the case to that. No skill behavior changes.
