---
bump: patch
---

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` block a skip of the content scans under their current lefthook job names (`standards-pre-commit-content`, `standards-pre-push-content`, `standards-gitleaks`), not only the older `guardrails-remote-*` names. They also block a scan tag (`content-scan`, `gitleaks`, `guardrails`, `security`) in `LEFTHOOK_EXCLUDE` or in an `exclude_tags` list of a `lefthook-local` file. The block message names the jobs, the fix, and what is not a fix.
