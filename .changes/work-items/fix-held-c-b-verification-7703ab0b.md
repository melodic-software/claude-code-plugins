---
bump: patch
---

### Fixed

- **`setup` offers all five canonical role remaps, and keeps open items covered through one.** The role-label pass named three roles; it now names `owner-decision` and `session-owned` with their defaults too. Before a remap it lists the open items that carry the old label and, on a yes, adds the new label beside the old one until the binding change is on the default branch. An `owner-decision` remap also sets `config.hold_labels`.
