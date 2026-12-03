---
bump: minor
---

### Changed

- The turn-end result gate is now two Stop rows over the same script. Under `turn_end_result_gate: advisory` (the default) the warning comes from a background (`async`) row, so a turn end no longer waits for the tree hash; the warning reaches Claude on the next turn and is no longer shown to you. Under `enforce` a synchronous row keeps blocking a recorded `FAIL` once, unchanged. Under `advisory` and `off` that synchronous row still starts `node`, reads the option and exits before any git work: a hook config cannot gate on a plugin option before a process starts, and the option is read from user or managed settings rather than the environment, so the gate stays in the script.
