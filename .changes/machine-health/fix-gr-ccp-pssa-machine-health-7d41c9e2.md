---
bump: patch
---

### Changed

- The PowerShell scripts of `machine-health` follow the shared PSScriptAnalyzer rules. A check now passes its id, category, commands and failure text to `Invoke-HealthCheckEnvelope.ps1` as parameters and returns its result. Custom checks that set the variables `$id`, `$category`, `$commands` and `$result` work as before. A check that returns no result, or more than one, is reported as UNKNOWN with the text `did not produce exactly one health result`.
- `monthly-run.ps1` changed in layout only. The `setup` check reports an installed copy as older and offers to refresh it.
