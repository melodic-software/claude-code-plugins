---
bump: patch
---

### Changed

- `ci-health.mjs` reads every GitHub Actions runs page in one concurrent round with `exclude_pull_requests=true`, so a busy repository's run history returns in about one page's latency instead of up to twelve sequential pages (32s to 3-4s on this repository); a quiet repository now spends up to the same 12-call ceiling instead of 4 (#20701).
