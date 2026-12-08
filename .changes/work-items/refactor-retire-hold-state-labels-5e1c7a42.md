---
bump: minor
---

### Removed

- The tracker binding key `config.hold_state_labels` is removed; a binding that still sets it is read as before and the key is ignored. It only exempted labels-storage items from the Work status hold, and labels-storage items carry no status, so it never changed the frontier answer. Drop the key from any binding that sets it.
