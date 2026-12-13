---
bump: patch
---

### Changed

- **`pull-request`: the ready flip's head waits and the merge-queue wait wake on pull request events.** `ready-wait.sh head` and `head-left` listen on the pull request's event stream and read its head over REST when the stream attaches, after each event, and once when the wait times out, instead of a GraphQL read every 5 seconds. The new `ready-wait.sh queue` replaces the merge phase's sleep loop, which the guardrails `block-pr-poller` guard refuses in the background: it reads the pull request's state and queue membership after each event and every 10 minutes, since leaving the queue sends no event. Without GitHub Event Streams, both read on a timer (every 10 seconds; the queue wait every 90).
- **`pull-request`: the waits for a CI run to register read every 10 seconds over REST.** `ready-wait.sh push-runs` and `ready-run` send a conditional request, where an unchanged answer costs no rate limit, instead of `gh run list` every 5 seconds.
- **`pull-request`: the merge phase never passes `--admin` on a merge-queue base.** `--admin` merges past the queue, so the merged tree never ran the merge-group checks; the phase arms `--auto --match-head-commit` instead.
- **`prerequisites.json` declares `gh` 2.105.0 or later and the `gh stack` extension 0.2.0 or later**, so `/harness-ops:prerequisites` flags a machine whose `gh` has no `gh event listen`.
- **The GitHub provider reference's waiting rule puts event waits first** and polls only where Event Streams is unavailable.
