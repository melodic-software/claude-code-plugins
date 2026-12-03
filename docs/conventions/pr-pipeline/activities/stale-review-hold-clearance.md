# Stale review hold clearance

| Reason | Cleared when |
|---|---|
| `stale-review-hold` (a label a review lane added, every hold comment since it was last removed naming an earlier head) | a trusted move took the branch off the newest held head, and one of the pull request's own commits since each held head (not reachable from `main`, so an `Update branch` brings in none) is not a merge; both review lanes passed on the current head with a whole review each (status job succeeded, review-complete notice and no hold notice for it, and the head changes neither review caller); no lane leaves a CRITICAL finding (`critical-findings: 0` from the security lane, every finding inline for the security lane and any lane a hold names, no unresolved lane thread at `CRITICAL`, nor one with no one readable severity from those strict lanes; an `IMPORTANT` thread is reported and keeps nothing); and a `critical-security` hold's lane left at least one `CRITICAL` inline finding at the held head, each in a file one of those commits changed (a finding only the summary carried stays for a person). The head and the hold comments are read again just before the removal. A lane that still finds the cause holds the new head again. `ci-status` counts the lanes App's removal only after its own newest `stale-review-hold` comment names a head no hold comment names, while none names the event's head (hold comments counted from the label's last removal before it went on), and only when the base commit's `recheckStaleHold` (the same predicate) passes again with the job's own token at the head the comment names, as it was when the App removed the label, including the check-signed-commits hold, other lanes App markers and a person speaking up to the removal; a later head is judged by its own review lanes, as after a person's lift |

It removes only a label whose newest `labeled` event has the lanes App, or for `stale-review-hold` a
review lane, as its actor, and keeps it
when an App comment
written or edited since then carries any marker other than the escalation being judged (another
`babysit-merge-*` marker, another lane's). With `merge.escalation-freeze-on-comment` true it also
keeps it when a person commented, reviewed or left a review comment since that event (a bot
account, such as an AI review or another lane, does not count); false, it logs that and keeps
nothing for it (`stale-review-hold` keeps it either way). A trusted move is read with the job's own
token, never from comment text: the PR head is in this repository, the newest push on its branch
since the label went on landed the current head, and the head is none of the recorded resume keys.
With `merge.escalation-trusted-push` true, every such push must also be by a `human` of the base
`trusted-actors.json` (matched by id; never the lanes App, so its own push never lifts its own
stop); false, a push by any of our own actors counts (an id anywhere on that list, or the lanes App),
each such pusher who is not a listed human is logged, and a push by any other account still keeps the
label (`stale-review-hold` keeps the listed-human rule). A
read that fails keeps the label. Every other reason waits for a person: the security, intent and
decision stops (`feedback-uncertain`, `feedback-disputed`, `feedback-unadjudicated`,
`feedback-question-*`, `feedback-round-cap`, `feedback-not-converging`, `dependency-security-close`,
`dependency-escalate` and `dependency-escalate-<owner reason>`, `superseded-by-main`), the protected-path and own-patch stops (`ci-fix-protected-path`,
`unexpected-path-staged`, `conflict-patch-*`), and those with no cause-gone evidence yet (`repeat-cap`,
`feedback-invalid`, `feedback-partial`, `feedback-incomplete`, and the other
`dependency-*` stops). Removing the label this way approves nothing: `ci-status` still fails a
review-lane hold the lanes App unlabeled, and hold paths still need a trusted person's approving
review. Rules: `.github/scripts/pr-merge/clear-escalations.mjs`.

Accepted risk: a person's request relayed through an App posts as a Bot account (`claude[bot]`
replying to an `@claude` mention that asks to wait), and so does a third-party App writing "needs
a human"; neither keeps the label. A person who wants the hold comments themselves or adds the
label back.
