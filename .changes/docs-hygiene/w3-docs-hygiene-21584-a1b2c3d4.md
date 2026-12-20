---
bump: minor
---

### Added

- Add consumer `exclude_paths` glob list to `schemas/docs-hygiene.schema.json`, `reference/config.md`, all six audit skills (`audit-noise`, `audit-derivability`, `extract-ssot`, `audit-encapsulation`, `audit-progressive-disclosure`, `compress`), and a shared `lib/exclude-paths.sh` loader wired into `audit-noise/scripts/detect.sh`, `audit-encapsulation/scripts/detect.sh`, and `compress/scripts/audit-scan.sh` with unit and scanner tests.

### Changed

- Reword `agents/compare-labeler.md` frontmatter description to positive framing (`Written for /docs-hygiene:compress.`).
