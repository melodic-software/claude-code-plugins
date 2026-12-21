---
bump: patch
---

### Changed

- Split `skills/chart/scripts/test/cli.test.ts` into `cli.test.ts`, `cli-signals.test.ts`, and `cli-reports.test.ts` with shared `cli-helpers.ts` to run synchronous CLI tests in parallel under `node --test`.
