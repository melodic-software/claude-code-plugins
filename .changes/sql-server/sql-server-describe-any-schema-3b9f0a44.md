---
bump: minor
---

### Added

- `defaults` takes `write.maxRows`, `write.confirmAbove`, `acceptedClients` and `audit.keepText`, which reach each environment with its own `write` block, and `scripts.maxBytes`, `scripts.limits` and `audit.scripts.keepText`, which reach each one with its own `scripts` block, so a config with many write environments sets them once. An environment's own value wins, and no default turns writes or scripts on. `describe_environments` reports the merged values, and a config reload judges a default change on every environment that takes it: a raised ceiling, an added client or `keepText` turned on waits for the next start, and the opposite applies on the next call.

### Changed

- Turning an environment's `audit.keepText` or `audit.scripts.keepText` off now applies on the next call instead of waiting for the next start, and writes one `text-dropped` audit line naming the environment, the flag and the config fingerprint in force; turning it on still waits.
