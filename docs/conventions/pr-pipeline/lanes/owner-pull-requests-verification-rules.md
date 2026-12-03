# Owner pull requests: verification rules

A top-level comment on a lanes App PR is answered the same way, through the same tick and no new
trigger, when a person on the trusted-actor list wrote it, a line of it starts `PR-fix lane:` in
any letter case outside a fenced code block, and no lanes App comment whose first line is
`<!-- pr-unblock:answered-comment <id> -->` answers it yet (`address-feedback.mjs`
`askedComments`). The sweep takes such a comment after the fix requests, with the same newer-than,
send-once and three-round bounds, and a review completion dispatches a head with one even with no
unresolved thread. `address-feedback-select` lists up to ten, oldest first, in `threads.json`'s
`pr_comments`, as data like a finding body, and none on a PR carrying the human-gated label, one a person
opened, or one that changes `.github/workflows/`. The model reads them with the review-thread tool's `comments`, makes no edit for
them, and records each `answered`; `publish-feedback` posts one top-level comment per answer,
starting with that marker line, after the thread replies and only when they escalate nothing,
skipping a comment edited or answered since. The sweep sends the head again for a comment
edited after the last round, or left over when a round answered its ten, within the same bounds.
A round that answers only comments still counts toward the round cap. To start a round at once, an account on the
trusted-actor list dispatches the lane directly:

```bash
gh workflow run pr-unblock-address-feedback.yml -R melodic-software/claude-code-plugins -f pr-number=<n>
```

That run names no dispatcher run, so the gate checks that account as the actor, and the select
step judges the threads as above.

A lane escalation's human-gated label does not stop the other fixers that could clear its cause.
`resolve-conflicts`, `fix-ci` and `fix-docs` work a PR carrying the label when `gate-source.mjs`
reads it as a lane escalation (the conditions below), no person has commented, reviewed or replied
in a review thread since the label went on (they may want the lanes to wait; GitHub's timeline
shows no reply inside an existing review thread, so the PR's review comments and reviews are read
too, and a failed read holds it), and no escalation since then names a reason of the activity's
own, read from the `- Reason:` line `report-escalation.sh` writes (`ci-fix-*` is `fix-ci`'s,
`feedback-*` `address-feedback`'s, `dependency-*` `review-dependency`'s, any other
`resolve-conflicts`'s). Their dispatchers and base-code jobs (`resolve-conflicts-select` and
`pr-refine.yml`'s `select-passes` through `lane-hold.mjs`, `fix-ci-context`) read it; anything
else, a person's label included, holds the PR as `awaiting-human`, and `do-not-merge` holds it in
their `labels-absent`. `check-signed-commits`' escalation holds the PR too, even under a lane
escalation: a `github-actions[bot]` comment whose first line is `<!-- check-signed-commits hold -->`,
written or edited since the label was last removed, holds `resolve-conflicts`, `fix-ci` and
`fix-docs`, leaves `address-feedback` to the fix-request rule above, and keeps
`clear-escalations.mjs` from removing the label; the same marker from any other account is not
read. When they work past the label, the write runner lifts only the human-gated hold for that
push. That verdict is read once,
before the model turn: a person who comments, or a hold that lands, while the run works does not
stop that run's push (the next dispatch reads it), and `do-not-merge` still does. The label stays on, and
`pr-merge` refuses the PR until it comes off.

On a PR carrying the human-gated role label (`needs-human` unless the base's tracker binding in
`docs/conventions/work-items.yaml` names another), `address-feedback` works a thread only when it carries
a fix request, after the lane's escalation when there is one. Without such a
thread the dispatcher starts nothing and the select step skips with `awaiting-human`, so the PR
stays held; with one, the write runner lifts only the human-gated hold for that run, and
`do-not-merge` still stops it. `pr-merge` refuses the PR either way.
