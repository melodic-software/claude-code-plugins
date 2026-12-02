---
bump: patch
---

### Changed

- `/visualization:visualize` routes a diagram the person asks to have in FigJam to `/figma:figma-generate-diagram` (if enabled), unless `hosted_canvas` is `deny` or the resolved medium keeps delivery on the machine, and, when the `SendUserFile` tool resolves in the session, also sends a local HTML page to the person unless the resolved medium keeps delivery on the machine.
