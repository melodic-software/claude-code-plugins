---
bump: patch
---

### Changed

- Set `WIT_WRITE_SPACING_S=0` in `create-item.test.sh` (`run_create`) to eliminate redundant stub sleeps, and add regression tests for `wit_write_pause`'s default `1`s spacing in `common.test.sh`.
- Extract `morning-brief-test-lib.sh` and split `morning-brief.test.sh` into three balanced suites (`morning-brief-{a,b,c}.test.sh`) with explicit `# test-scope:` fixture headers.
