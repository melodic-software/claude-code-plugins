---
bump: major
---

### Removed

- The `test-weaken` edit guard hook and the `test_guards_enabled` option moved to the new `testing-hooks` plugin, so testing now ships no hooks. If you turned `test_guards_enabled` on, install `testing-hooks@melodic-software` and set `test_guards_enabled` there; the setting under `testing@melodic-software` no longer does anything. Both plugins can be enabled together, and neither needs the other.
- The `stdin_read_timeout` option, which only bounded how long a hook waited on its input. With no hooks left in testing it did nothing; `testing-hooks` keeps its own `stdin_read_timeout`.
- The unused `test-scan.sh` post-edit hook script, which no hooks file had run since can't-fail findings moved to `/testing:audit`, and the hook launcher and hook libraries only it used.

### Changed

- `/testing:setup check` lists the consumer test globs the `testing-hooks` guard does not cover by comparing them with the shipped adapter globs, which generate the guard's rows, rather than reading a hooks file. It no longer asks the agent to check for `node`, which only the removed hooks needed.
- `scripts/time-config.sh` times only the config resolver, since the hook it also timed is gone.
