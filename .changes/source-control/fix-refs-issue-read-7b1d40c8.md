---
bump: patch
---

### Fixed

- **`pull-request create`: a `Refs: #N` the request names gets its issue read.** The read was tied to
  the linkage prompt, which is skipped when the request already gives the line, so `## Remaining`
  could say only that the rest of the issue stays open instead of listing its open items. Every
  `Refs:` line now gets the read, the always-loaded `create` row says so, and the one-line form is for an issue that was read and has no items.
