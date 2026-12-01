---
bump: minor
---

### Changed

- The observer's hook latency check reads hook timing from the session's own transcript, in the
  same tail read as the account check, instead of session-telemetry's per-session hook log. It
  works with session-telemetry off. A hook is named by its event and the label the transcript
  records; Stop hooks are timed on every firing, other events on the firings the transcript
  samples.

### Removed

- The `observer_hook_log_dir` option. A value already set is ignored.
