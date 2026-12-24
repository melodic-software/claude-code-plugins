---
bump: patch
---

### Changed

- The Windows check and remediation scripts no longer carry comment-based help; `reference/windows/check-catalog.md` describes each check. The catalog now says that a stopped trigger-start service is not a finding, how listener owners, browser extensions and firewall program states are read, and what a check must pass to `Invoke-HealthCheckEnvelope.ps1`. Its event log section now shows the query that the check runs. Results are the same.
