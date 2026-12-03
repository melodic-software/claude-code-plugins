---
bump: patch
---

`ci-health.mjs` reads every GitHub Actions runs page in one concurrent round with `exclude_pull_requests=true`, so a busy repository's run history comes back in about one page's latency instead of twelve sequential pages (32s to about 3-4s on this repository). A quiet repository now spends up to the same 12-call ceiling instead of 4.
