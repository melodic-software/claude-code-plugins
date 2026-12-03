# Lane scans and gate rules: eval and intake gates

`pr-unblock`'s `address-feedback` dispatches come from `pr-dispatch-feedback.yml`, also scripted,
on `workflow_run` `completed` of `pr-review-hosted` and `pr-review-security-hosted`. It takes only
the upstream run id from the event and reads the rest back. It dispatches
`pr-unblock-address-feedback.yml` when the upstream is a `pull_request` run of one of those two paths in
this repository whose actor and triggering actor satisfy the broker's review-upstream rule (attempt 1 by the lanes App, or any attempt triggered by a listed human; when a review event's latest attempt was a bot re-run, the dispatcher falls back to the sibling broker-accepted review run at that head, or skips naming the attempt and triggering actor if none exists), exactly one open non-draft PR into `main` has its head, the lanes App or an
[adopted owner](owner-pull-requests-eligibility.md) opened that PR, it carries no `do-not-merge`, both lanes' newest reviewed-head markers
name the head, an unresolved thread exists that `address-feedback` would keep (left only by the
reviewer bot, one the lane never answered where a fix request, below, follows the reviewer bot's
finding or sits in a thread a trusted person opened, or answered by a trusted human after the lane escalated it; on a PR carrying the
human-gated label, only one whose answer is a fix request, unless a lane escalation put the label
on: the lanes App added it last, its `work-items:escalation lane=pr-unblock` comment (pr-unblock
or fix-ci) followed within a minute, no other marker is on its comments since, no review-lane
`claude-lane-hold` names the current head or is open, and no `check-signed-commits` hold is open,
per
`.github/scripts/pr-unblock/gate-source.mjs`; anything ambiguous keeps the fix-request rule, and
the label stays on, and `clear-escalations.mjs` removes it only while no address-feedback round
record is on the lanes App's comments since it went on; to stop the lane working such a PR, a
person adds `do-not-merge`, since re-adding a label already on records no event), the head has no
`pr-unblock / address-feedback` check run (one that started before the head's newest
`pr-unblock / publish-feedback` check run stops counting when that run skipped `no-model-turn`
(the round handled nothing) or `finding-stands` (it left a finding standing at that head), and
the round cap still bounds the retries; a limit stop keeps its
reset hold and counts toward `limit-stops-per-head`; since such a head may see no later review,
each scheduled `pr-unblock-dispatch.yml` run's completion also starts a sweep that decides each
such head as for its newest completed review run, under three such skips at that head, and
sends up to five rounds a tick (`SWEEP_TICK_CAP`) once every decision is made, each PR at most
once), and no `pr-unblock-address-feedback.yml` run titled
`PR Unblock address-feedback #<n>` is still queued or going (both lanes finishing at once). Then it
runs the base's resolve-config for that PR and head with `address-feedback` selected, so only that
slot's `applies-when` is decided, and dispatches only when the `pr-unblock` lane and its
`address-feedback` and `publish-feedback` slots are enabled and `address-feedback` applies. It records `pr-feedback-dispatched-<upstream id>-<run
id>`, which the gate and the broker read to tie the run to a review of the PR's current head.

It also runs on `workflow_run` `completed` of `pr-review-comment-relay`, which a person's new
review comment on a lane branch starts (`pull_request_review_comment` `created`, no permission,
no checkout, no secret). It reads the relay run back and dispatches as above, with the relay run
as the upstream the record names, only when the run succeeded, its actor and re-runner are both
listed humans (never the lanes App), its `pull_requests` name the PR, and an unresolved thread
the lane escalated was answered by a listed human (a fix request alone keeps the tick's sweep); only check runs started after the relay run count. The gate and
the broker accept that upstream by path, event and actor id
([ADR 0088](../../../adr/0088-relay-a-listed-humans-review-comment-to-the-feedback-dispatcher.md)).
GitHub starts no such run on a conflicted PR; that reply is picked up by the review run after
`resolve-conflicts` pushes.
