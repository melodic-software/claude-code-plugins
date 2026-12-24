---
bump: patch
---

### Changed

- The PowerShell scripts of `machine-health` follow the shared PSScriptAnalyzer rules. A check now passes its id, category, commands and failure text to `Invoke-HealthCheckEnvelope.ps1` as parameters and returns its result. Custom checks that set the variables `$id`, `$category`, `$commands` and `$result`, or that call `New-HealthFailureResult` in their own catch, work as before. A check that returns anything other than one health result is reported as UNKNOWN, with an error that says what to return.
- `monthly-run.ps1` changed in layout only. The `setup` check reports an installed copy as older and offers to refresh it.
