---
bump: patch
---

### Changed

- `/visualization:visualize` routes a diagram the person asks to have in FigJam to `/figma:figma-generate-diagram` (if enabled), and, when the `SendUserFile` tool resolves in the session, also sends a local HTML page to the person's device unless the resolved medium keeps delivery on the machine.
