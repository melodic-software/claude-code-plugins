---
bump: major
---

### Removed

- `/bugs:scan` no longer reads `filing_posture` from `docs/conventions/bugs.yaml` or the other bugs layers, so the notice about it is gone too. It reads `filing_posture` only from `docs/conventions/work-items.yaml`, and uses `manual-only` when that file does not set it. A value left in a bugs layer is ignored, and `/bugs:setup check` warns about it. The config reference drops that layer from the resolution order and drops the key row, and the schema now describes the key as ignored.

### Fixed

- `/bugs:scan` now says filing needs both `--track` and `filing_posture: allowed`, and a lane rule alone never enables it. Its unattended Step 7 row files only when the Step 6 posture gate allows; otherwise it reports only.
- The scan, setup and write skills, the README, the config reference, the schema and the retirement record drop wording that had gone stale: "for one release", "no longer reads", and two coaching sentences in `/bugs:write`. The instruction to ask for a screenshot of a visual defect stays.
