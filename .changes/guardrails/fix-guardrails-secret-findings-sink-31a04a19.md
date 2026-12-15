---
bump: none
---

Internal only: `secret_findings` in `content-scan.sh` writes its line-less rows to fd 3, which its callers open on the whole-file sink, instead of reaching the caller's variable. A test stub matches only the secret grep. Behavior is unchanged.
