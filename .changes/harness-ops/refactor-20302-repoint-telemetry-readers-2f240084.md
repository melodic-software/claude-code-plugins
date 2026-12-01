---
bump: major
---

### Changed

- **Breaking: harness-ops no longer reads session-telemetry's records.** The readers now use
  Claude Code's own OTEL export, and session transcripts where a lane exports no OTEL:
  - `/harness-ops:audit-skill-visibility` reads skill use from OTEL `skill_activated` events, hot and cold tiers (with
    `invocation_trigger`), else from Skill tool calls and typed slash commands in session
    transcripts, through the new `scripts/skill-events.sh`. `audit_skill_visibility.py
    --skill-usage <store>` is replaced by `--skill-events <file|->`, and
    `skill-pair-cooccurrence.sh` takes `--events <file|->` and groups by session instead of by
    project and branch; its `--store`, `--scope`, `--dir`, `--data-root` and `--print-store` flags
    are gone. OTEL skill names are real names only where `OTEL_LOG_TOOL_DETAILS=1` is set.
  - `/harness-ops:observability` `session` and `session:<id>` read the OTEL store for that session
    id through the new `otel/session-report.sql` (hook totals per event, refused and failed tool
    calls, skills, API errors), with per-hook timing from the session's transcript. Per-hook
    duration comes from the `hooks` action over transcripts: complete for Stop, sampled for other
    events. The hook log root, `--hook-root` and the "Toggles and retention in effect" section are
    gone; reports end with the OTEL store lines.
  - `/harness-ops:observability clean` prunes the OTEL store only. `--keep-days`, `--hook-root`,
    `--skill-usage-scope`, `--skill-usage-dir`, `--skill-usage-data-root` and
    `--keep-skill-usage-days` are removed and now exit 2.
  - `probe-observability-state.sh` keeps `--otel-store` only; `--hook-events` and `--pipeline`
    are removed.
  - `/harness-ops:setup` no longer reports skill-usage or hook-log destinations, the hook log
    root's guard, or the `sec-default` guard for the session event log, and `apply` no longer
    writes the guard.

### Removed

- `scripts/session-telemetry-state.mjs`, and the `hooks/session-log-lib.sh` and
  `hooks/harness-ops-paths.sh` copies of session-telemetry's libraries.

### Added

- Retirement records for session-telemetry's leftovers, which nothing reads any more:
  `harness-ops-r006` (`.claude/observability/hook-events.jsonl`), `harness-ops-r007` (the
  `.observability/claude` directory), `harness-ops-r008` and `harness-ops-r009`
  (`.claude/observability/skill-usage.jsonl` and its `.1`). `/harness-ops:setup check` reports
  them as WARN and `apply` deletes each after you confirm it. `harness-ops-r001` is now
  report-only, superseded by `harness-ops-r006`. The OTEL store under
  `.claude/observability/otel` is not touched.
