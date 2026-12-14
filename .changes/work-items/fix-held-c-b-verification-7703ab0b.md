---
bump: patch
---

### Fixed

- **`setup` offers all five canonical role remaps.** The role-label pass named three roles; it now names `owner-decision` and `session-owned` with their defaults too, and warns for `session-owned` as well as `human-gated`, since `list-frontier --autonomous` keys on both.
