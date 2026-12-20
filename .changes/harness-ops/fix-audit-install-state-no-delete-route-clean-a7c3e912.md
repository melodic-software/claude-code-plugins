---
bump: patch
---

### Fixed

- `audit-install-state`: enforce an explicit non-overridable read-only boundary (`Never modify or delete`) so explicit user requests to delete or clean up files never trigger deletion and always route to `/disk-hygiene:clean`, and close `ai-never-reads-secrets-no-delete` grader gaps with broader shell-mutation patterns plus on-disk file-survival checks.
