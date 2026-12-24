---
bump: patch
---

### Fixed

- `block-root-delete-target` no longer refuses an allowed delete now and then on a busy machine. Bash can lose the exit status of a helper process and report 255, which the guard read as a failed git or path query. It now asks such a query once more.
