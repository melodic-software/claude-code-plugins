---
bump: patch
---

### Changed

- The audit skips discovery probes for checks the catalog already has, resolves process paths once instead of twice, and fetches the CISA KEV list through the shared egress allowlist wrapper. Reports, logs and check results are unchanged.
