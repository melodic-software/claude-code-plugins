---
bump: patch
---

### Fixed

- Take a fresh `move-scope-check.sh snapshot` before every move in `/instruction-placement:realign` and always pass `--before` so pre-existing uncommitted changes (such as user edits or an uncommitted suppression entry) do not block a correct move (#24099).
