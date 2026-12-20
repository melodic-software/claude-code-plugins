---
bump: minor
---

### Added

- `work-item-tracker`: add core `set-status <id> <state>` verb that follows `status-storage` (writing the `Work status` field on `field` storage with no mirror label, or updating mapped status/hold labels on `labels` storage via `set-labels`), driven by `config.hold_states`, `config.hold_labels`, and `config.role_labels`.
- `work-item-tracker`: add `set-labels` adapter verb for `github` and `local-markdown`.

### Changed

- `work-item-tracker`: unify the status-and-hold rule across `CONTRACT.md` and `reference/tracker-seam.md` so one single source of truth defines `Work status` vs label storage and hold transitions.
