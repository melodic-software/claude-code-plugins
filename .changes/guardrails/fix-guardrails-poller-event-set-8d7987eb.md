---
bump: patch
---

### Changed

- `block-pr-poller`'s reason now says `/source-control:pull-request monitor` waits on one fixed event set and, without that skill, to pass the same `--event` list on every `gh event listen` wait, since each different event set opens another subscription and each account has a limited number.
