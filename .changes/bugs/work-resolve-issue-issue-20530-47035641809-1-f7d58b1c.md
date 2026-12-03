---
bump: patch
---

### Fixed

- `/bugs:scan` now says filing needs both `--track` and `filing_posture: allowed`, and a lane rule alone never enables it. Its unattended Step 7 row files only when the Step 6 posture gate allows; otherwise it reports only.
- The scan, setup and write skills, the README, the config reference, the schema and the retirement record drop wording that had gone stale: "for one release", "no longer reads", and two coaching sentences in `/bugs:write`. The instruction to ask for a screenshot of a visual defect stays.
