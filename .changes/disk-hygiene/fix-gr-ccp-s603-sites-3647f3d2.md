---
bump: patch
---

### Security

- Hook telemetry starts no program for a sink value that begins with `@`, as the shared shell library already does. Before, it ran the project file of that name.
