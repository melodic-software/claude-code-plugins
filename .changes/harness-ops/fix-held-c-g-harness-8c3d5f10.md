---
bump: patch
---

### Fixed

- **`audit-performance`: the escape-hatch line says `--subprocess-timeout` governs the spawn baseline only**, matching the script's help text; the `claude --version` and `ps` probes keep their own limit.
