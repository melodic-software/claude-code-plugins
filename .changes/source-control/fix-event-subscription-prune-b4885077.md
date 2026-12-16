---
bump: patch
---

### Fixed

- **`pull-request`: a merge or monitor run that ends deletes the event subscriptions of every merged or closed pull request on the account, not only its own.** A pull request that merged from the queue after its session ended kept its subscriptions until they expired, and they piled up until `gh event listen` hit the account's limit. The new read-only `terminal-pr-subscriptions.sh` prints the subscription IDs; each delete stays its own literal `gh event subscription delete <id>`.
- **`pull-request`: a `gh event listen` rejected for the subscription limit is reported, pruned and retried once.** `monitor-poll.sh` and `ready-wait.sh` print an `EVENTS-LIMIT` line instead of falling back to polling silently.
- **`pull-request`: a multi-PR watch keeps its event streams when the stream of a pull request it already saw merged or closed ends**, as it does when another session deletes that subscription.
