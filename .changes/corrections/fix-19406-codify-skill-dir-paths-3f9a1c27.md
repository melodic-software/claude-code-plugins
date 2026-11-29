---
bump: patch
---

### Fixed

- `/corrections:codify` says its `actions/` and `reference/` files are under the skill directory, not the plugin root, so the session reads `skills/codify/actions/findings.md` instead of a missing `actions/findings.md` at the plugin root, which an eval run denies.
