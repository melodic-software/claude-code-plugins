---
bump: minor
---

### Added

- The `block-lefthook-content-skip` guard (Write and Edit) and `block-no-verify` (Bash and PowerShell) now refuse a `lefthook-local` override that names `guardrails-remote-pre-commit-content` or `guardrails-remote-pre-push-content`, the secret and machine-path scans. `block-no-verify` also refuses a `LEFTHOOK_EXCLUDE` that names one of those scans, or one whose value comes from an expansion it cannot read. Normal `lefthook` runs, other `lefthook-local` edits and other `LEFTHOOK_EXCLUDE` values still pass. Both share `block_no_verify_enabled`.
