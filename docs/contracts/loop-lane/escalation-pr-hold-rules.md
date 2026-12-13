# Cross-lane PR hold: rules

Holding a **pull request** is a different act from escalating a tracker item, and this section owns
it separately because the two acts fail differently: a tracker escalation waits for the attended
queue, while a merge-capable lane may act on a PR within minutes, so a hold carries a hard
real-time deadline. A hold that lands after the merge is not a hold.

- **The `do-not-merge` label is the only cross-lane hold.** It is the only hold label lanes, sessions and people set (automation also
  holds a merge on the other labels in `lib/merge-hold-labels.json`):
  `needs-human` and `needs-session` take work off the unattended path and lift only as
  [owner hold labels](escalation-owner-holds.md) says. Lanes, sessions and people set
  `do-not-merge`; a
  PR held from creation opens with it (`gh pr create --label do-not-merge`). ci-status reads no
  body or comment text and no `pr-unblock/*` stop status. The label is enforced
  server-side: the org ruleset requires the `ci-status` check, whose `check-contract` step fails on the
  `do-not-merge` label and re-evaluates on `labeled`/`unlabeled`, so applying the label flips a
  SHA-bound required check with no bypass actors. A PR already in the merge queue is held by the
  same check: its merge-group run's `ci-status` re-reads the label and fails, and the queue removes
  the PR. A label that lands after that run's `ci-status` passed does not stop the merge, so on a
  queued PR also dequeue it (the `dequeuePullRequest` command under **Hold a PR** in
  [operator steering holds & confirm](operator-steering-confirm.md)). A PR **comment is advisory**: an escalation
  comment on the PR obliges nothing until the label is on.

- **Hold first, explain second.** The moment a lane decides a PR must not merge, it applies
  `do-not-merge`, before drafting the escalation comment and before assembling the supporting
  evidence. Explain-then-hold inverts the deadline: the drafting time is exactly the window a
  merge-capable lane needs, and drafting against a snapshot means the explanation can describe a PR
  that no longer exists in that state.

- **Freshness re-read before any hold action.** Immediately before applying a hold, or acting on a
  hold decision drafted earlier, re-read the PR's live `state` and `mergedAt`. A hold decision
  formed against a stale snapshot can target an already-merged PR, and announcing its state from
  that snapshot misleads every downstream reader.
