---
bump: patch
---

### Fixed

- Hardened `pull-request/scripts/monitor-poll.sh --until-settled` to require consecutive settled polls (`MONITOR_POLL_SETTLE_POLLS`, default 2), emit a `SETTLED <sha> pass=N fail=M` summary line on settle exit, and treat zero-finding `chatgpt-codex-connector` summary comments as non-urgent so background watches do not wake prematurely mid-CI.
