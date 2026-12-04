---
bump: patch
---

### Fixed

- The README and the `filing_posture` schema description no longer say `/bugs:scan` reads the key from the bugs plugin's layers for one release. It reads `filing_posture` only from `docs/conventions/work-items.yaml`, and uses `manual-only` when that file does not set it.
