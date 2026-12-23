---
bump: minor
---

### Changed

- `/harness-config:audit-automation-gaps` gives a verdict at the default verification level: the same context applies the gate table and the report says so. It lists the gaps it can evidence, with no target count.
- `/harness-config:audit-pass` lists the `/doctor` handoff as a follow-up instead of an open lane, so nobody resumes a run, and re-runs its lanes, to file that output.
- `/harness-config:audit-instructions` and `/harness-config:unhobble` accept a before/after eval that shows no loss, as well as a closed watch, before a rule that governs a situation is deleted.
- `/harness-config:unhobble decide` presents one memo with a recommendation per decision and asks you, instead of running two blind agents on it.
- `/harness-config:audit-instructions` no longer loads the record of which models each check was considered for and declined; it moved to `reference/criteria-history.md` for whoever edits the catalog.
