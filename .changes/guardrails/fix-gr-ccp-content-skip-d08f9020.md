---
bump: patch
---

### Fixed

- `block-no-verify` and `block-lefthook-content-skip` block a skip of the content scans under their current lefthook job names (`standards-pre-commit-content`, `standards-pre-push-content`, `standards-gitleaks`), not only the older `guardrails-remote-*` names. They also block a scan tag (`content-scan`, `gitleaks`, `guardrails`, `security`) in `LEFTHOOK_EXCLUDE` or in an `exclude_tags` list of a `lefthook-local` file, and a `skip` or `only` on all of `pre-commit` or `pre-push` there. The block message names the jobs, the tags, the fix, and what is not a fix.
- `block-lefthook-content-skip` judges an Edit by the text it leaves in the file. An Edit that removes the last skip of a scan passes, also when `old_string` holds only part of the entry. An Edit that adds one line to an existing `exclude_tags` list, or removes only one of several skips, is blocked.
