---
bump: minor
---

### Removed

- The tracker binding key `config.hold_state_labels` is removed, and the binding schema no longer accepts it. On labels storage the human-gated role label or a `hold_labels` label already held every item it named, so the frontier answer is unchanged; drop the key from any binding that sets it.
