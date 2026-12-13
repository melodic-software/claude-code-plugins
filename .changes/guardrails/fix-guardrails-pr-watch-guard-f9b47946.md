---
bump: minor
---

### Changed

- block-pr-poller denies `gh pr checks --watch` in the foreground, the background and a Monitor command, and `gh run watch` unless `-i` (`--interval`) is 90 seconds or more, since gh re-reads every 10 and 3 seconds by default. Both reasons point at `/source-control:pull-request monitor` and the full `gh event listen` event set. The fallback it names when Event Streams is not enabled is now `gh run watch <run-id> -i 90 --exit-status`.
