---
bump: patch
---

### Added

- `/work-items:decompose`: with a `jira` binding, whose adapter creates no items, the publish step routes the approved breakdown to `/atlassian:spec-to-backlog` (if enabled).
- `/work-items:triage`: with a `jira` binding, a request to create a ticket routes to `/atlassian:triage-issue` (if enabled).
