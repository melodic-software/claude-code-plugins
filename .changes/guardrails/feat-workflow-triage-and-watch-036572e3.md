---
bump: patch
---

### Changed

- Replace unredirected `gh run watch` recommendations in `block-pr-poller.sh` with `monitor-poll.sh --until-settled --no-events` for pull requests and `gh run watch <run-id> --compact --exit-status -i 90 >/dev/null` followed by `gh run view` for single non-PR runs.
