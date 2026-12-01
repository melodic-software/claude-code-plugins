---
bump: patch
---

### Changed

- `/code-tidying:batch-simplify`'s description and `## Boundary` routing now name a single path alongside a single file as the bundled `simplify` skill's job. A path passed to this skill still runs the `48h` sweep over it and is never handed to `simplify`, because what `simplify` reviews under a path target is not documented; the pointer record says why.
