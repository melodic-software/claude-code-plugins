---
bump: patch
---

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- `verify-load.sh` reports UNKNOWN (exit 3) instead of FAIL when an expectation is unmet and the probe session never called Read on the trigger file. It also reports the CLI's real exit status: a probe cut by `--timeout` says it timed out, and a stderr excerpt over 200 bytes is marked as cut.
- The `remove-shims.sh` canary's UNREACH line includes the start of the CLI's stderr (or "nothing on stderr"), so a rate limit or crash can be told apart from other failures.
