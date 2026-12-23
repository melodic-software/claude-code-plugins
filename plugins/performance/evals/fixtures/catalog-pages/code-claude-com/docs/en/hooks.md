# Fixture page for https://code.claude.com/docs/en/hooks#hook-handler-fields, https://code.claude.com/docs/en/hooks#common-fields, https://code.claude.com/docs/en/hooks#run-hooks-in-the-background, https://code.claude.com/docs/en/hooks#timeouts

- Make the hook command faster, or narrow it with `if`
- Add an `if` permission rule so the process spawns only when both match; the filter is best-effort
- `async: true` on a command hook that never gates (async hooks cannot block and have no enforced timeout)
- Remove the duplicate copy
- Set an explicit `timeout` on the hook
- Keep the Stop gate to fast, change-affected tests and the full suite to the pre-PR gate (full-suite-every-change and reduced-gate-no-backstop rows); set an explicit `timeout` above the measured test time (hung-hook-default-timeout row); send flaky tests to `/testing:fix-failing`, never a retry inside the hook; any time target is this repository's own, since no source sets one
