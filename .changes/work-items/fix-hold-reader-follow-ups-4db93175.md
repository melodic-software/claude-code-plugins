---
bump: patch
---

### Fixed

- **`triage` sweep: a human-gated status under `hold_states`**: the sweep counts a Work status of either human-gated name as human-gated while `config.hold_states` is unset, and only the one it lists when it is set.
