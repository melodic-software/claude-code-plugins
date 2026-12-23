---
bump: patch
---

### Fixed

- `/guardrails:setup check` now says when the `block_fix_request_post_enabled` row was read without `docs/conventions/guardrails.yaml`, whose `fix_request_post: allow` turns that guard off.
