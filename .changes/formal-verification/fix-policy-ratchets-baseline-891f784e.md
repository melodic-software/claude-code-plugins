---
bump: patch
---

### Fixed

- Assert the signal exit status directly inside the `SIGINT`/`SIGTERM` chart-drawing and file-writing test bodies in `plugins/formal-verification/skills/chart/scripts/test/cli.test.ts` so every test body carries an explicit assertion.
