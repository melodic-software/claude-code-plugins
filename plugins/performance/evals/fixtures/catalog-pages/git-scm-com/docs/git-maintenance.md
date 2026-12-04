# Fixture page for https://git-scm.com/docs/git-maintenance, https://git-scm.com/docs/git-maintenance#Documentation/git-maintenance.txt-prefetch

- `git maintenance start` (on Windows it schedules schtasks tasks), which runs the `incremental` strategy on a schedule; manual maintenance defaults to `geometric` since 2.54.0
- Maintenance `prefetch` task (hourly; writes refs under `refs/prefetch/`, never updates tags)
- Maintenance `prefetch` task, as in `foreground-fetch-cost`
