---
bump: patch
---

### Fixed

- The manual `lint` script no longer loses findings when PSScriptAnalyzer stops with "Object reference not set to an instance of an object" in a file that calls `Export-ModuleMember`. The two rules that read the exports run in calls of their own, after all other rules.
- An error of a rule fails that script and is shown. Before, the script passed when no other rule had a finding. The message of a failed lint or format run also says how to fix the cause.
