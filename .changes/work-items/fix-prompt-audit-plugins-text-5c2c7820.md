---
bump: patch
---

### Fixed

- **`create-item` on the GitHub adapter honors the binding's `config.hold_states`.** It picked the held Work status, and recognized bare status names, from the built-in `WIT_HUMAN_FLOOR_STATUS_STATES` alone, while the binding and the frontier let `config.hold_states` replace that list. A configured hold state now wins the Work status value and counts as a status name. The tracker seam's "Held for a person" rule and the work-loop drain's human-gated definition now name `config.hold_states`, with `WIT_HUMAN_FLOOR_STATUS_STATES` as the default when it is absent or empty.
