---
bump: patch
---

### Fixed

- The lanes table lists `maintenance-tidy-code-upkeep` and `post-merge-test-mutation` as daily, matching their schedules.
- The Models pointer names `.github/lane-config.json` (`modelRoutes`) for the config-backed lanes that read it, and the Trust-root paths pointer names `merge.diff-check.floor-paths` in place of a `hold_paths` key that does not exist.
