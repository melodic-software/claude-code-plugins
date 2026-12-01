---
bump: minor
---

### Changed

- `/code-tidying:batch-simplify` invoked with one path and nothing else now hands that path to the bundled `simplify` skill, when it resolves in an attended session, and runs no batch; it reports `Handed off: /simplify <path>`. A scope with the path (`48h <path>`) still runs the batch, and `--unattended` never hands off. The description and the `## Boundary` routing name a single path alongside a single file.
