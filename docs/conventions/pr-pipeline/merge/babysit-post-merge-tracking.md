# The local babysit lane: post merge tracking

- **Repeat queue ejections.** `merge.max-queue-ejections` (default 2, at most 20) stops the
  wrapper enqueuing a head the merge queue has removed that many times for failed checks since the
  head last changed; the queue would eject it again on the same commits. A push resets the count.
  At the cap, a removal whose merge-group run failed on infra alone is not counted:
  `merge.queue-ejection-infra-causes` (default every cause) names which. Every failed job's failure
  annotations must name a cause (`rate-limit`, `read-floor`, `verify-unreadable`, `kill-switch`,
  `lost-runner`), apart from lines that only report it, each line of an annotation judged alone;
  outside `CI Status` a cause line must start as its producer writes it. Or the job, other than
  `CI Status`, must have failed on main's run of that workflow at the time too, on every line it
  failed with beyond the exit line, and there must be one (`main-red`). Every cause excuses a removal only once each one's named
  reset, or an hour when it names none, has passed. Each excused removal gets a
  `::notice title=queue-ejection::` line. A removal whose run or annotations cannot be read counts. An unreadable timeline, or 20 timeline items with no head change among them, refuses the
  enqueue. A refused head gets one `<!-- babysit-merge-queue-ejections -->` comment naming the
  failing `merge_group` runs. Under `merge.lane-prs` `native`, `enable-auto-merge` applies the
  same cap before it arms a lanes App pull request (see [Native auto-merge](auto-merge-arming.md)).

- **Stale check inputs.** `merge.check-inputs` lists git pathspecs the pull request checks read.
  When the base changed one since a pull request's merge base, the wrapper updates the branch from
  the base (`update-branch`, a merge) instead of enqueuing it; the new head enqueues on a later run
  once its checks pass. The answer comes from the local full-history clone of the base (never a
  shallow or partial one) with no API read; a head the clone lacks is fetched by SHA. The shared-copy registry (`scripts/shared-copies.txt`) counts
  only for a pull request whose own changes since the merge base touch the registry or a canonical
  or copy path it registers at the base tip, since a pull request touching none of them merges
  cleanly whatever the base registered; every other listed path counts for every pull request.
  With the registry listed, a canonical the pull request carries (its canonical or a copy touched,
  or a copy newly registered) that the base changed is refused as `shared-copy-sources-changed:`
  instead of updated: an update leaves the copies the pull request generated from its own
  canonical, so the fix is merging the base and running `scripts/sync-shared-copies.sh`. The wrapper
  escalates it: one `<!-- babysit-merge-shared-copy-escalation -->` comment naming the canonicals,
  the head and the fix, then the human-gated role label, both unchanged by a rerun at the same head;
  the `head-moved` clear removes the label once the head moves. On a lanes App pull request,
  pr-unblock's `sync-shared-copies` activity answers it with no model and no person: the dispatcher
  sends one run per refused head, a base-code job merges the default branch tip and runs the base's
  sync script, refusing a head that changes the script, its registry or `scripts/lib`
  (`shared-copy-tooling-changed`) and any write the base-tip registry lists as no copy
  (`shared-copy-path-unregistered`) and a merge that is not clean, which resolve-conflicts cannot
  take while the label holds it (`shared-copy-merge-conflicted`, queued for a session), and
  `apply-shared-copies` pushes one merge commit under
  patch-rules.json's `shared-copies` row, which admits only registered copies; when the merge
  already holds current copies, the commit is the merge alone. The new head moves
  past the refusal, so the next pr-merge sweep clears the label. Any
  doubt, an update the API refused with a 4xx (its status and message recorded as `updateError`),
  or a Dependabot head enqueues as before. An update with no answer (a timeout, no status, a server
  error) may have landed, so it holds the old head instead. Empty or absent updates nothing.

- **Dependabot.** A dependency-manager author is never eligible for a local unattended merge. The
  pr-merge lane owns Dependabot pull requests (below).

A human here is a GitHub user, not the agent identity and not an automation login, with write or
admin permission on the repository.
