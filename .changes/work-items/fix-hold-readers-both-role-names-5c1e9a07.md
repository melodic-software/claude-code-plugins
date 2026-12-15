---
bump: patch
---

### Fixed

- **`triage` sweep and `attend-queue`: both human-gated names**: under a human-gated remap, the sweep lists items carrying the mapped label or `needs-human` and, on field storage, a Work status of either name, and the attend-queue flip removes both labels.
- **`work`: candidate discovery names the hold labels**: the `--autonomous` frontier description now says it excludes, on label storage or with an unset Work status, `needs-human` under a remap and the `hold_labels` labels.
