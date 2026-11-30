---
bump: patch
---

### Fixed

- A `github-access` settings file may only lengthen the cool-down settings (`cooldown_default_s`, `cooldown_search_s`, `cooldown_cap_s`) past their defaults and keeps `page_cap` to six digits, so a cloned repository cannot make reads retry sooner than the defaults allow; `GHX_<KEY>` in the environment may still set any value.
- A `log_keep_lines` larger than `log_max_lines` no longer rewrites the call log every hour without trimming it.
- `babysit-readiness-gate.sh` given `--extra-self` judges with those logins when the `gh api user` lookup is refused as `Resource not accessible by integration`, as it is on a GitHub App installation token; any other failed lookup still reports `READINESS_UNPROVEN reason=identity-unresolved`.
