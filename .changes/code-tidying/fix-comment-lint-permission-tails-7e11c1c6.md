---
bump: patch
---

### Fixed

- The comment lint (`comment-lint.py`) passes a trailing comment on a `<scope>: read|write|none` entry of a workflow or job `permissions:` block in a `.github/workflows/*.yml` or `*.yaml` file, the reason zizmor's `undocumented-permissions` audit asks for. A comment on `contents: read`, on such a line outside a `permissions:` block, or in any other file is still flagged.
