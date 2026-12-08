---
bump: minor
---

### Added

- The `testing-hooks` plugin: the `test-weaken` edit guard from `testing`, with no skills, so it can stay on while the testing skills stay off. It carries the PreToolUse rows for every test file the shipped adapters claim and the `test_guards_enabled` and `stdin_read_timeout` options, and behaves as it did in `testing`. Turn it on with `test_guards_enabled` for `testing-hooks@melodic-software`; while `testing` still ships the same hook, turn the option on in only one of the two.
