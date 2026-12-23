---
bump: minor
---

### Removed

- `/playbooks:repo-sweep`: the hygiene catalog's `compress` step, because the action it ran is retired. The fleet audit runs five docs-hygiene steps. A sweep already under way whose checklist lists `compress` ticks it `not-applicable`.
