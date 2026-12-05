---
bump: minor
---

### Changed

- The pull-request monitor's watch over several PRs (`monitor-poll.sh --pr <N>,<M>`) now attaches one `gh event listen` stream per PR and reads a PR only when its own stream wakes, instead of polling every PR on `--interval`. The `--safety-interval` safety poll still reads every PR. When any PR's stream fails to attach (for example at the account's subscription limit) or ends mid-watch, the watch stops the other streams and polls every PR on `--interval`, as before.
