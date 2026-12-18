---
bump: patch
---

### Fixed

- **`script_dry_run` and `script_commit` allow scripts when unreadable server triggers cannot fire on the script.** The module check now queries `sys.server_trigger_events` alongside `sys.server_triggers` (such as AWS RDS SQL Server's encrypted platform triggers) and allows a server-level trigger whose SQL definition cannot be read only when all of its subscribed events have `event_group_type` `NULL`, belong to the closed set of modeled atomic server, login, server role, credential, audit, extended-event and database security/audit events, and cannot be fired by any submitted script batch or reachable module body. Unmodeled events, event groups, missing event metadata and readable triggers with transaction control still fail closed, and module-check refusals now name the offending object kind and name.
