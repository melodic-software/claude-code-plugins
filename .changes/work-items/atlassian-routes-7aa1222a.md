---
bump: patch
---

### Added

- `/work-items:decompose`: with a `jira` binding, whose adapter creates no items, a Confluence page source routes publishing to `/atlassian:spec-to-backlog` (if enabled) with the approved slices kept; any other source is reported for manual entry.
- `/work-items:triage`: with a `jira` binding, a request to create a ticket routes to `/atlassian:triage-issue` (if enabled).
