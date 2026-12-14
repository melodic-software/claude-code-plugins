---
bump: patch
---

### Fixed

- **`pull-request`: ending a merge or monitor run deletes the event subscriptions of every merged or closed pull request on the account, not only its own.** The new read-only `terminal-pr-subscriptions.sh` prints the ID of each subscription whose pull request reads `MERGED` or `CLOSED`, from one subscription list read and one GraphQL state read; the agent deletes each with its own literal `gh event subscription delete <id>`. A merge-queue pull request whose session handed back `queued` and ended merged with nobody left to delete its subscriptions, so they piled up until `gh event listen` hit the account's limit; the next session that ends any merge or monitor run now clears them. A run that ends `queued` or held also clears them before it reports.
- **`pull-request`: a `gh event listen` refused for the account's subscription limit is reported, pruned and retried once.** `monitor-poll.sh` prints one `EVENTS-LIMIT` line and `ready-wait.sh` one on stderr when gh's error names the limit, instead of falling back to polling silently. On that line the monitor deletes the merged and closed pull requests' subscriptions and re-arms its watch once; refused again, it keeps polling and says the limit holds it there.
