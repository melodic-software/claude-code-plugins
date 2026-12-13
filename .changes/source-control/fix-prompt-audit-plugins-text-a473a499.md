---
bump: patch
---

### Fixed

- **`pull-request` monitor no longer calls a failed security check a non-blocking triage trigger.** Section 3.1.5 said a security check run in `FAILURE` was "not an automatic merge block", while `readiness.md` Gate 2, `merge-readiness.sh` and the same section's opening line block every failed check `merge_guard_ignored_checks` does not name. It now says the classification does not clear the check, and Gate 2 holds the merge until the check passes or that setting names it.
