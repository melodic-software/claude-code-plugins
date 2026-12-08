---
bump: patch
---

### Fixed

- `pull-request` no longer asks a run to copy a lifecycle checklist into working notes, and `templates/checklist.md` is removed.
- `pull-request` monitor watch lines no longer carry comment text: a `COMMENT`, `INLINE-COMMENT` or `REVIEW` line names the author, the review state and the item id, so a newline in a commenter's body can no longer forge a watch line.
- `pull-request` monitor check and status lines show a check-run name or status context that holds a control character or backslash JSON-escaped, so a crafted name cannot forge a watch line either, while checks are still grouped by their raw names.
