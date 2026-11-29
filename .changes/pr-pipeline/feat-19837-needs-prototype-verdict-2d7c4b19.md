---
bump: minor
---

### Added

- Intake's triage verdict can send an issue to `needs-prototype` in place of `ready`: `apply-verdict.mjs` writes that Work status, posts a verdict comment saying so, and runs no admission. A flag still holds the issue at `needs-owner-decision` first. While `models.issue-status` maps no `needs-prototype` option, the verdict applies as `ready` and the run warns why. The triage sweep counts `needs-prototype` as triaged.
