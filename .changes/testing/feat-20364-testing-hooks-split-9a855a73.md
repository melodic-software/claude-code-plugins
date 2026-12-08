---
bump: major
---

### Removed

- The `test-weaken` edit guard hook and the `test_guards_enabled` option moved to the new `testing-hooks` plugin, so testing now ships no hooks. If you turned `test_guards_enabled` on, install `testing-hooks@melodic-software` and set `test_guards_enabled` there; the setting under `testing@melodic-software` no longer does anything. Both plugins can be enabled together, and neither needs the other.

### Changed

- `/testing:setup check` lists the consumer test globs the `testing-hooks` guard does not cover by comparing them with the shipped adapter globs, which generate the guard's rows, rather than reading a hooks file.
