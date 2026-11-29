---
bump: patch
---

### Fixed

- `block-foreground-wait` no longer refuses a Monitor command that waits with an `until` loop. On PreToolUse it moved from the `Bash|PowerShell` row to its own `Bash|Monitor` row, which hands it the Monitor call itself rather than a Bash copy of it ([Match Monitor commands](https://code.claude.com/docs/en/hooks#match-monitor-commands)), so a Monitor call passes and a foreground Bash `until` or `--watch` without `run_in_background` is still refused. Injected skill commands still run it. Both refusals now say to set `run_in_background` to true or run the command with Monitor.
