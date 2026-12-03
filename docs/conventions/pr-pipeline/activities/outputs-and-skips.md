# Outputs and skips

Each leaf reports:

- A verdict: `pass`, `fail`, `neutral` or `skipped`.
- Findings in the detector-findings shape ([`detector-findings`](../../../contracts/detector-findings/README.md)),
  for the commit the leaf judged. A new commit gets a new verdict, even when its content is
  unchanged.
- An artifact bundle per [`record-bundle`](../../../contracts/record-bundle/README.md).
- A check run named `<lane> / <leaf>`, for example `pr-refine / simplify`; a composite gets none.

A skip reports as a neutral check with one reason from the schema's `$defs/skip-reason`:
`not-applicable-paths` (a `paths` predicate missed, or every matching path was left out of
`changed-paths`), `not-applicable` (a label, event, work-class, `mergeable` or `draft` predicate
missed), `prerequisite-missing` (among others, mergeability still unknown at the gated head after
bounded re-reads), `cost-gated`, `awaiting-human` (among others, a `labels-absent` label is on the
PR), `superseded-sha`, `disabled-by-config`, `untrusted-trigger` (a fork, no same-repository PR, or an
actor or author not on the trusted-actor list), `workflow-modified` (the token broker refused a
write lane's mint for a workflow file the PR itself changes), `kill-switch` (a lanes kill switch
stopped the run: its own kill-switch step, or the token broker refusing a write lane's mint on a
pull request for a switch turned on after that step; the pr-unblock dispatchers dispatch the head
again once the switch lifts), `rung-up` (a fix-ci run's patch is
held back for one retry one model rung up, [Lanes](../README.md)), `no-model-turn` (an address-feedback
round whose model never ran, so the scan uploaded no replies), `finding-stands` (an
address-feedback round's reply job, when an adjudicator let a disputed finding stand and the head
did not move, so no review run starts the round that fixes it), `clean-merge` (a resolve-conflicts
round whose base merge left no conflict, so no model ran and the push job commits the merge),
`lane-stopped` (a pr-unblock stop `escalation-routes.json` routes to a failing status: on a select
job's activity check it ends the head; on a push, reply or verdict job's check the dispatcher
retries the head under its per-head cap), `pass-only` (a pass-only address-feedback round's reply
job, which ran no model and only resolved fail-note threads a pr-verify pass superseded; the
dispatcher's release reads skip it), `stop-resolved` (an address-feedback or fix-ci select job found
no stop standing on its head, whether or not one ever did), `awaiting-session` (an address-feedback
select job whose head's stop already sits in the `needs-session` queue, so it does not escalate
again), `owned-branch` (a fix-ci select job on a pull request whose head branch
`merge.refire-skip-branches` lists: the workflow that owns the branch rebuilds it, so a fix-ci push
would race the rebuild), `gate-hold` (a review-dependency select job whose head's only CI Status
failure is the trust-gate hold only a person clears: no model turn ran, and the dispatcher sends
the head again once CI Status passes on it), or, for an issue run under
`models.issue-dimensions`, `research-first` or `probe-first` (its Uncertainty), or
`split-required` (its Size is `split`). Issue mode posts no check, so work-resolve-issue.yml reports those three dimension skips
on the issue instead, to no person: `research-first` and `probe-first` park at Work status
`confirmed` beside admission's comment naming the next step,
as admission parks the same refusal, and `split-required` goes back through intake, whose split
files its sub-issues ([Issue mode](../pr-run-activity.md#issue-mode)). Silence is not a skip, with three exceptions that
post no check: a fork PR, whose read-only token cannot write checks; a `pull_request` event sent
by the lanes App; and a run on any other event whose run job gated no head SHA.

Each review finding goes to an independent validator. Valid: fix it and reply with a citation.
Invalid: reply with a cited disagreement. Unsure: an adjudicator judges it
(`adjudicate-feedback.mjs`), as it judges a disputed finding; only a finding at the security tier a
person decides (a `CRITICAL` rating, or a security-review finding with no rating the lane reads)
and a thread a person opened or directed go to that person (`feedback-uncertain`,
`feedback-disputed`). A script resolves bot threads after the reply; human threads stay open for
the human.
