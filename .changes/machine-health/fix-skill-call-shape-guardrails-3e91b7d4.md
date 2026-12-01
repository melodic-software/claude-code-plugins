---
bump: patch
---

### Fixed

- The audit and setup skills' PowerShell commands now pass the guardrails hook. Each command calls its script through a variable (`$run = Join-Path …; & $run`, `$lib = Join-Path …; . $lib`) instead of a computed call target (`& (Join-Path …)`), which guardrails refuses because it cannot rule out git. Before this, every audit run was blocked at its first command on hosts with guardrails enabled.
