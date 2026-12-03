# The pr-verify commit status: status checks

A same-repository pull request head and a merge-group commit get a commit status with context
`pr-verify` from the writers below. On a `pull_request` run for a judged author's non-draft head
into the default branch from this repository, `ci-status`'s `Require a pr-verify pass on this
head` reads the pull request's `pr-verify` state, one `GITHUB_TOKEN` GET of the combined status, and
fails until it is success, so `CI Status`, the one required check, refuses an enqueue before
pr-verify's pass. A commit status belongs to the commit, and a pass to one pull request, so the
state counts only when the head's latest `pr-verify` description starts `#<pr>:` and a space, as the verdict
writers below start it (`merge-holds.mjs` `verifyState`, which `rerun-ci-status`, the
already-judged re-post and `lift-verify-fail` read with too); another pull request's status at the
same commit, and a success no verdict wrote, count as none. Its one error line is
`merge-holds.mjs`'s `verifyMissingLine` when the pull request has no state and
`verifyNotPassedLine` otherwise, from the hold config's copy (`verifyHold`), the one pr-verify's
resolver reads the line with; a hold config whose `merge-holds.mjs` has no `verifyHold` holds no
head. A read that fails, a list cut short, or a hold config with no `merge-holds.mjs` fails with a re-run
line pr-verify does not judge. An author pr-verify does not judge (or an author step that
did not decide) and a lanes App baseline-only change pass with no read; a fork head is not read,
since the review-lanes step already fails it ([Review-lane holds](../holds/review-lane-holds-labels-and-triggers.md)). Each writer
that weighs a FAIL lifts it by the one rule the merge gate uses, `merge-holds.mjs` `pathLifters`
over the trusted-actor list's people at the head, run as `node merge-holds.mjs lifters
<reviews.jsonl> <trusted-actors.json> <head>`. Four writers post it:

1. `pr-verify.yml`'s `report-status` job, on the upstream run's head, each description starting
   `#<pr>:` and a space for the verdict's pull request. A `pass` or `pass-notes`
   posts success (`pr-verify <VERDICT> on this head`). A `fail` reads the pull request's reviews:
   a trusted approval of the head posts success (`pr-verify FAIL lifted: <logins> approved this
   head`), none posts failure (`pr-verify FAIL on this head`), and reviews or a trusted-actor list
   that do not read post failure. After a failure it reads the reviews once more and posts the
   lift if an approval landed meanwhile. A lanes App baseline-only change (`native-baseline`) posts
   success, unbound, since ci-status passes that change without a read. An `already-judged` skip
   re-posts the head's own judged verdict, lift included, only while the head has no `pr-verify`
   status for that pull request (`verifyState` over the combined status endpoint's latest per
   context), so a status another pull request at the same commit earned gives way.
   That path uploads no verdict, so after the post it uploads a `verify-status-<pr>-<head>`
   marker, which names the head for `rerun-ci-status` (below); a re-run that finds the head's
   status for that pull request already posted names the marker again, so an upload that failed
   is repaired by re-running the job. Every other skip posts nothing,
   and the job skips without a runner. A run the lanes kill switch stopped posts nothing until
   `maintenance-reconcile-lost-runs` re-runs it, as the kill-switch clear text below says.
2. `ci-status` on `pull_request`, for an author pr-verify does not judge (above): success,
   `author not judged (merge.verify-authors: <value>)`, unbound, so it is no pass for a pull
   request pr-verify judges. A post that fails turns `CI Status` red.
3. `pr-dispatch-feedback.yml`'s `lift-verify-fail` job, after `pr-review-approved.yml` relays an
   approval. It resolves the pull request from the head SHA: the one open pull request into main
   from this repository whose head is that SHA, else a notice and no post; a read that fails fails
   the job. When that pull request's `pr-verify` state is not success and `pathLifters` names
   someone, it posts success, starting `#<pr>:` and a space: `pr-verify FAIL lifted: <logins> approved this head` over a
   failure, `pr-verify not passed at this head; lifted: <logins> approved this head` over pending
   or no status.
4. `ci-status` on `merge_group`, on the group commit: success only when its verify gate step
   passed, failure otherwise. A post that fails turns `CI Status` red.
