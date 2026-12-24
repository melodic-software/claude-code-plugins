---
bump: patch
---

### Changed

- The `audit` report shows ISO dates, keeps table rows intact when names contain pipes, cuts names and ids over 120 characters in every appendix table, and names remediations that still need approval, which the run log records too. Results keep the `browser-extensions` check id, summaries over 240 characters are shortened instead of dropped, reliability figures cover seven days, winget text output is read past progress frames with truncated package ids named, and `Restart-StoppedService.ps1` always writes a JSON array.
