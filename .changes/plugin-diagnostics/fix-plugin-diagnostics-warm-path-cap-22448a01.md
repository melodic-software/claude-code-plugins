---
bump: patch
---

### Fixed

- Cap `hook-failure-audit.sh` warm-path transcript reads at
  `HOOK_FAILURE_AUDIT_TAIL_BYTES` (default 2,000,000 bytes), falling back to
  the capped tail scan and advancing the cursor to the end when transcript
  growth exceeds the cap.
