# Review-lane holds: escalation markers

- **A stopped lane does not hold ci-status.** A `pr-unblock/*` failure status is read only by
  `enable-auto-merge.mjs`, which does not arm the head. A stop that needs a session puts
  `needs-session` on the PR, including the review round cap, an uncertain finding and a disputed
  finding, and a session's answer on the thread restarts address-feedback. A stop with no label
  leaves the condition it stopped on, which blocks the merge by itself:
  - `address-feedback` (`feedback-not-converging`, `-not-landed`, `-invalid`, `-partial`,
    `-publish-failed`, `-incomplete`, `-stood-open`, `-verifier-open`): a review thread stays
    unresolved, and the ruleset requires thread resolution.
  - `resolve-conflicts` (`workflow-staged`, `unexpected-path-staged`, `repeat-cap`,
    `unresolved-conflict`, `conflict-patch-invalid`, `conflict-patch-not-applied`): the lane pushed
    no merge, so the conflict stays, and GitHub merges no conflicted PR.
  - `sync-shared-copies` (`shared-copy-workflow-staged`, `shared-copy-patch-invalid`,
    `shared-copy-patch-not-applied`): the human-gated label pr-merge's
    `shared-copy-sources-changed` refusal put on stays until the head moves.
  - `fix-ci` (`ci-fix-round-cap`, `ci-fix-empty`, `ci-fix-invalid`, `ci-fix-not-applied`,
    `ci-fix-weaken-retry`): the failing check stays red, so ci-status fails.
  - `review-dependency` (`dependency-invalid`): no merge marker is posted, and pr-merge merges a
    review-tier update only on one (tier `review` above).

A review usually finishes after ci-status first reads it, so on a full run (not a label flip or
body edit) ci-status's review-lanes step waits: it polls each lane whose run on the head has not
completed, every 60 seconds for at most 15 minutes (`REVIEW_WAIT_SECONDS`) and stopping 4 minutes
before the job's timeout (`REVIEW_STOP_MARGIN_SECONDS`), reading that run once a poll, then judges
both lanes as below. A lane with no run is not waited for. A review still running at the cap fails as before,
naming the automatic re-run, so no manual re-run is needed. Then `pr-dispatch-feedback.yml`'s
`rerun-ci-status` job re-runs the ci-status job of the newest `pr-require-checks` run on the head
when a review caller completes (not when GitHub skipped it) on an open same-repository PR still at
that head and the other lane's newest run on the head has finished or never ran. While the other
lane is still going a re-run could only be red, and that lane's completion re-runs it, so a head
gets one re-run, not one per lane. A ci-status not started yet, or one that started after both
lanes finished, is left to read the reviews itself; an earlier one in progress is polled every 60
seconds for at most 10 minutes first. One that passed with its review-lanes step ending after both
lanes finished (it waited for them) is left alone too, since a re-run can only pass again. When a
PR Verify run on main uploads a verdict or a `verify-status` marker, `post-verify-notes` runs the
same `rerun-ci-status.sh` as its last steps, after its label changes and with no second runner
queue, for the pull request and head the name carries: it re-runs that head's ci-status only when its `Require a
pr-verify pass on this head` step and that pull request's `pr-verify` state, read by the step's own
`verifyState`, disagree (the step failed under a success, or passed under anything else), about one more `CI Status` run per verdict, and leaves a
run whose step was skipped or did not run alone. A read refused by the token's primary rate limit waits for
the reset inside the same 10 minutes; a reset past them fails the job, naming the reset, since
nothing else re-runs a ci-status left stale. The merge-group run re-checks the labels, and also
fails while the queued PR carries `pr-verify-failed`, which a `pr-verify` pass removes, at a new
commit or at the same head: once a trusted person edits the body, and only trusted people have
edited it since the FAIL, that head is judged again (`resolve-pr.mjs` reason `body-edited`), so a
FAIL on the body or the issues it links needs only the body fixed, no new commit. A
`pull_request` run does not read that label: a red ci-status there stops `pr-verify` from judging
the next head, so the pass that removes it would never come.
`fix-ci` keys on `ci-lanes`, so a hold or a pending review never summons it.
