---
bump: patch
---

### Fixed

- **`setup` offers all five canonical role remaps, and checks what carries the labels first.** The role-label pass named three roles; it now names `owner-decision` and `session-owned` with their defaults too. It never changes a label on an item or a pull request: it keeps a role's current mapping while any open item or pull request carries the current label, and binds a new `autonomous-eligible` label only when the user confirms that every open item already carrying it is approved. A `human-gated` or `owner-decision` remap also sets `config.hold_labels`, and the listings are repeated right before the binding change merges.
