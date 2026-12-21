---
bump: minor
---

### Added

- Support enterprise, org, and user billing endpoint resolution
  (`--enterprise`, `COST_ENTERPRISE`, `morning_brief.enterprise`) in
  `/work-items:morning-brief`, with actionable 403/404 diagnostics when
  organization billing is enterprise-managed.
