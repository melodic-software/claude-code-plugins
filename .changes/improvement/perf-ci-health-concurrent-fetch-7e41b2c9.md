---
bump: patch
---

### Changed

- `ci-health.mjs` reads GitHub Actions run history through a pool of at most 12 concurrent requests with `exclude_pull_requests=true`, retrying a page once after a server error or a dropped connection but never after an HTTP 4xx, so the default four weekly windows return in about one page's latency instead of up to twelve sequential pages (32s to 3-4s on this repository). Every run now reads all 3 pages of each window, 12 run-history calls by default, where a quiet repository used to need as few as 4 (#20701).
