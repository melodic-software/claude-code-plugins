# Native auto-merge: copy drift

`merge.lane-prs` (default `native`) decides whether the merge gate still handles the lanes App's
pull requests. Under `native` the `merge` job's candidate listing does not ask for them, so the gate
never scores, escalates, toggles or enqueues one; native auto-merge and `ci-status` are their whole
merge path. Owner pull requests the lane adopts and Dependabot's are listed and gated in both
modes, and the post-merge check, the full-run dispatch, re-firing refused runs and clearing
escalations run in both modes. `gate` lists the lanes App's pull requests for the gate as well;
the `enable-auto-merge` job arms them in both modes.

While the lanes kill switch is on (`CLAUDE_LANES_DISABLED` or `CLAUDE_LANES_REPO_DISABLED` reads
anything but `false`), `ci-status` fails every lanes App pull request, so one armed before the switch
was turned on stops in the merge queue; owner and Dependabot pull requests are not affected.
Once the switch is lifted, the next `maintenance-reconcile-lost-runs` run (hourly) re-runs the
failed `ci-status` of each open lanes App pull request whose newest checks run the switch failed on
its first attempt, at most three per run, merge-critical first; while the switch is on it reads
nothing. A pr-unblock run the switch stopped mid-run posts its check neutral `kill-switch`, which no
dispatcher counts as handling the head, so the next dispatcher run after the lift (the half-hourly
`pr-unblock-dispatch.yml` tick, or a review completing at the head) dispatches it again, at most
`limits.limit-stops-per-head` times per head, `SWEEP_HEAD_CAP` for `address-feedback`.
`ci-status` enforces the hold paths on every lanes App pull request,
so one added after arming stops the merge without waiting for this job: its step
`Fail a lanes App pull request on kill switch, hold path, verifier or veto` runs
`.github/scripts/pr-merge/merge-holds.mjs` as main has it, the module `enable-auto-merge.mjs` arms
by, over the live body and changed files (renamed-from paths included) against main's
`merge.diff-check.denied-paths` plus the path floor (`HOLD_PATH_FLOOR`, a constant of the module
main has, so a pull request cannot rewrite it), on each pull request event and in the merge
queue, where a red group removes the pull request. A push that adds a hold path fails `ci-status`
on its own head. A person on the trusted-actor list (as main has it) lifts it by approving that
head (their newest review of it that approves,
requests changes or was dismissed must approve). Then re-run `ci-status`, since a review does not.
Only an approving review lifts it: removing the human-gated label does not. The approval carries
to a later head whose every change since is a merge of the base (`merge-holds.mjs` `liftersOf`
and `approvalCarry`), so a base merge after a person's approval does not send the pull request
back to them:
