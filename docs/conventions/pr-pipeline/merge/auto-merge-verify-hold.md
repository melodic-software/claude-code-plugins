# Native auto-merge: verify hold

In the merge queue another author pr-verify judges holds on a pr-verify FAIL only (owner decision
2026-11-04, "Hold on FAIL only (Recommended)"), since an owner's credentials can queue a pull
request pr-verify failed. The step judges the author as `resolve-pr.mjs` does: not a dependency
manager's, and `merge.verify-authors` in the hold config's `pr-pipeline.yaml` (`lane-or-owner`
there: a `User` or `Bot` whose id the trusted-actor list holds). For such an author it runs the
same verdict reader and holds when it reports `verify:fail`, `verify:earlier-fail` or the
`merge.max-verify-fails` cap's `verify:repeated-fail` for the head (the base module's
`judgedAuthorHolds`; owner decision 2026-11-28, Q1 (B), holds the cap like any FAIL). A base
module that predates `judgedAuthorHolds` holds on the same three. No pass, a stale or
untrusted-spec pass, `verify:unreadable`, `verify:too-old` and a reader that does not judge it
leave it to merge. Before the reader, every
queued pull request that is not the lanes App's holds on the lanes App's pin, whatever
`merge.verify-authors` says, since the trusted-person arm pins and arms with the lanes App token: a
newest pin record that names another head, was edited, or whose edit time does not read holds it,
so a trusted person's pull request `enable-auto-merge` armed at a passing head does not merge a
later push (`pinHold`). With no lanes App pin, or a newest unpin record (below), nothing holds here.
With the lanes kill switch on, a queued pull request that is not the lanes App's and whose newest
lanes App pin record is a pin, edited or not, holds too (`switchHold` with its issue comments), so
an arm the lanes App made stops with the switch; one a session armed, with no lanes App pin or a
newest unpin record, is not held by it.
It reads the issue comments for the pin and the kill switch, and the reviews, bodies blanked, for
the approval lift, and no file list; an author pr-verify does not judge reads its reviews only
under a pin hold, so hold paths and cost paths stay the lanes App's in the queue.
A trusted approval of the head lifts the FAIL hold (and `pr-dispatch-feedback.yml`'s
`lift-verify-fail` job turns the head's `pr-verify` status to success), but
[a pull request's author cannot approve it](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/reviewing-changes-in-pull-requests/approving-a-pull-request-with-required-reviews),
and the trusted-actor list names one person, so on an owner-login pull request the lift is a new
head that pr-verify passes. An author pr-verify does not judge passes once its pin check does, with
no verdict read, and every author on a pull request event is left to the merge gate or a person.
The step `Report the verify gate as the pr-verify status on the group commit` then posts this
step's decision on the merge-group commit as the `pr-verify` status (success only when the step
passed; [The pr-verify commit status](pr-verify-status-status-checks.md)). The step
`Read whether the queued pull request is the lanes App's` outputs `verify_judged` by the same
test, so the carried-read steps run for every judged author.

The trust hold has three checks. At PR open, report-outcome sets the `do-not-merge` label when
the issue already carries `provenance: untrusted`. At arm time, `enable-auto-merge` refuses it
through `evidence --lane-link`. In the merge queue, `ci-status`'s step `Fail a queued pull request
carrying a hold label` reads the queued pull request's linked issue when an automation opened the
pull request. The linked issue is its closing issues here, or with none, the one issue its plain
`Refs:` lines name, by the base's `refsIssue`. The step fails when that issue carries a label
containing `untrusted` in any ASCII case (as `babysit_merge_policy._untrusted` matches it), or had
one removed by a person off the base's trusted-actor list. A removal by a bot, or by anyone
through an App, holds too unless the base's `merge.untrusted-removal-bot-hold` is false
(this repository sets true); when it is false, the step logs it and holds nothing for it; a removal whose actor does not read always holds. A
lanes App pull request that does not link exactly one issue here also fails, so dropping the link
after arming does not skip the check, unless its files, read whole, are exactly the base's
`merge.baseline-file` (`merge-holds.mjs` `baselineOnly`, owner decision Q152 (B)); another automation's pull
request that links none passes. An
unreadable link, label list, timeline or trusted-actor list fails closed. So a label added after
the pull request opened, while it waits to be armed or sits in the queue, stops the merge, and a
person on that list lifts it by removing the label and re-queuing. A person's own pull request is
not read.
