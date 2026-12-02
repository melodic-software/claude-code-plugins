---
bump: minor
---

### Changed

- The pre-commit `format` entry runs `Invoke-Formatter` with only pwsh's own modules on `PSModulePath`, so a command name PSScriptAnalyzer cannot resolve no longer searches every installed module. A command from another installed module is no longer case-corrected or alias-expanded at commit; CI linting still reports it.
