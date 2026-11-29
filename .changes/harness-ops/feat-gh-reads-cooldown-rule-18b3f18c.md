---
bump: minor
---

### Changed

- With `SOURCE_CONTROL_GH=reads`, the gh read wrapper follows the shared rate-limit rule in `rate-guard.vectors.json`: a primary limit holds only its own pool (core, graphql, search, code_search), a secondary limit or Retry-After holds every pool, a repeated secondary limit doubles its last hold, a GraphQL refusal in a 200 body counts, a 5xx with Retry-After holds as a server error, and a hold file that does not parse stops reads (exit 75) until it is an hour old. Holds now live in one `cooldown-<pool>` file per pool; each hold is also written to the single `cooldown` file older copies read, and a hold an older copy writes there still holds. New `--gate` and `--record` flags let another gh-compatible CLI apply the same holds (ADR 0143).
