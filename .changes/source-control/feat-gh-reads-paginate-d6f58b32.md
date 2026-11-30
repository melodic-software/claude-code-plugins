---
bump: minor
---

### Added

- Guarded pagination: `gh api --paginate [--slurp]` reads go one page at a time, along `Link` (REST) or `endCursor` (GraphQL), each page with its own conditional request and a cool-down check before it, and print gh's own output shape. More pages than `GHX_PAGE_CAP` (default 100) fail with nothing printed rather than part of the answer. With `--jq`, `--template` or `--silent`, gh's own `--paginate` runs behind the cool-down check and is recorded.

### Fixed

- `review-venue.sh` reads every page of a failed job's annotations, so a skipped-validation annotation past the first 100 is no longer missed.
