---
bump: patch
---

### Changed

- Document the Claude Code 2.1.345 managed settings `permissions.webFetchAllowRulesSkipAsk` (WebFetch allow rules skip a broader ask rule) and `sandbox.allowManagedExcludedCommandsOnly` (only admins can exclude commands from the sandbox) in `skills/audit/reference/required-permissions.md`, so the audit reads a WebFetch ask rule and repository `excludedCommands` entries correctly when they are set.
