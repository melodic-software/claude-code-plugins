---
bump: major
---

### Changed

- Activate live triggers with `check-trusted-trigger` gates on `factory-intake.yml`, `factory-dossier.yml`, `factory-work.yml`, and `factory-sweep.yml`, and update `.factory.json` and `.github/lane-funding.json` (`#20855`, Slice 4b-2).

### Removed

- Retire 13 legacy intake, work, prototype, read/write, and polling maintenance workflows (`intake-triage.yml`, `intake-triage-elaborate-leg.yml`, `intake-reenter.yml`, `intake-label-outside-actor-activity.yml`, `work-resolve-issue.yml`, `work-unblock.yml`, `work-prototype-issue.yml`, `work-prototype-issue-build.yml`, `maintenance-audit-lane-runs.yml`, `maintenance-reconcile-lost-runs.yml`, `maintenance-monitor-signals.yml`, `pr-run-activity-read.yml`, `pr-run-activity-write.yml`) and `scripts/check-read-caller-keys.{sh,mjs,test.sh}` (`#20855`, Slice 4b-2).
