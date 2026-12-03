# Native auto-merge: ci status gate

The approval lifts no hold label, and a read that fails lifts nothing. `enable-auto-merge`
reads the same approvals and stops holding the pull request on the hold path, and the gate's risk
score (`evidence --lane-reviews`, `lane_risk_refusal`) drops its `high-path:` reasons for a path
on `diff_risk.Floor.high` or in `merge.diff-check.denied-paths` on the same approvals
(`babysit_merge_policy.path_lifters` and `carried_lifters`, which `test_merge_holds_sync.py`
holds equal to `pathLifters`, `liftsOf` and `baseMergeCarry`), so its other checks decide. The
approval lifts no aliasing path, symlink, submodule or mode change (`high-path:**`), cost,
trust-gate, manifest, file-cap or review-lane hold, and a review list or trusted-actor list that
does not read lifts nothing.
Both also hold a pull request that changes one of the merge gate's cost paths
(`diff_risk.COST_PATHS`: Pulumi, Terraform, Bicep and ARM template files). An
approval does not lift that hold. Only the owner's cost decision does, read as the gate's
`cost_decision` reads it: an unedited comment by a person on the trusted-actor list whose first
line opens `**Decision recorded.** Cost:` and that carries a
verbatim owner quote (`decisionGaps`, the shape the cost hold above states), on the pull request
or on its one closing issue after the pull request opened, linked from the body. That body edit re-runs `ci-status`. The decision
carries to a later head by the same `baseMergeCarry` as the hold-path lift, on the whole net
change rather than the hold paths alone. The module is read at the pull request's base commit, so a lanes App pull
request whose base predates the module fails `ci-status` closed until it is updated with main.
A pull request cannot weaken its own check, since the step runs the module as its base has it; a
change to `merge-holds.mjs` merges on the review lanes, and the lanes App's token, which carries no
`workflows` permission, cannot push a change to this workflow. A body edit re-runs
`ci-status` at once.

In the merge queue the same step also requires a verifier pass at the queued pull request's live
head: an unexpired `pr-verify-<pr>-<head>-pass` or `-pass-notes` artifact uploaded by a completed,
successful `workflow_run` run of `pr-verify.yml` on main here (`verdictHold` in `merge-holds.mjs`),
as the verdict reader below counted it and read its run (`--pass-out`). Whatever
GitHub does with an armed request when the head moves, the queue's check on the head it merges
holds a head pr-verify has not passed. The same trusted approval of the head lifts it, the path for a pull
request the gate sends to a person. It runs only in the queue, since a pull request event makes
no verdict read. On `pull_request`, `Require a pr-verify pass on this head` holds a judged head on
its `pr-verify` status instead ([The pr-verify commit status](pr-verify-status-status-checks.md)), a
failure pr-verify still judges ([Verifier verdict](verifier-verdict-trigger-and-spec.md)).
