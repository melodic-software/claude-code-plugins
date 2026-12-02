---
bump: minor
---

### Added

- The GitHub access module (`lib/gh-reads.sh`) now guards writes as well as reads: a write waits out a cool-down (exit 75), is logged, and starts a cool-down when refused, and is never cached. A server error with a Retry-After holds for at least 60 s, doubling within an hour up to 900 s (`cooldown_server_floor_s`, `cooldown_server_cap_s`); `GHX_SE_PASS=1` passes a server-error hold, never a rate-limit one.
