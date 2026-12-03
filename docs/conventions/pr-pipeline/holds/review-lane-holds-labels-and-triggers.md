# Review-lane holds: labels and triggers

Both review callers (`pr-review-hosted.yml`, `pr-review-security-hosted.yml`) pass
`hold-label: needs-human` and the same `hold-paths` to ci-workflows' `pr-review-cli.yml`. Their
status job adds the label and a `<!-- claude-lane-hold lane=<lane> sha=<head> criteria=<list> -->`
comment when the review returns a hold: `cost` (only for a real charge, as the wrapper's prompt
defines it) or `critical-security`. `hold-paths` only flags the files it names for extra security
scrutiny; a match never holds by itself. The security lane reads such a file's whole change and
what it gates, and only a CRITICAL finding there holds. The callers name
every entry of the narrow path floor above
(`Floor.all`, every class), and the security review's own criteria and eval cases
(`plugins/review/skills/security-review/**`, `plugins/review/evals/security-review-*/**`). All but
those last two are also the trust-gate paths ci-status's exempt-author and agent App check below
fails on.
`scripts/sync-hold-floor.py` writes both callers' `hold-paths` and that check's `hold_patterns`
from that floor, and `test_merge_holds_sync.py` checks that each matches every floor
entry.

No ruleset requires a review check (github-iac ADR 0017); ci-status, the one required check, enforces
them on every `pull_request` run, contract-only runs included:

- **The label holds.** ci-status fails while the PR carries the human-gated label (`needs-human`
  unless the base's `docs/conventions/work-items.yaml` binding names another). Removing it approves.

- **Only a trusted person lifts a review-lane hold.** A hold is the newest hold comment or the
  newest `labeled` event of the label by `github-actions[bot]` or `claude[bot]`, whichever is later,
  so deleting the comment does not lift it. The first removal of the label after it must be by a `human` of the base's
  trusted-actor list; a later removal is of a later label, such as an escalation
  `clear-escalations` lifts. A bot's or anyone else's lift, or none recorded, fails. To recover, a
  trusted person adds the label back, which starts a new hold, and a trusted person removes it.

- **`do-not-merge` is the hold.** report-outcome sets it on a lanes App PR that a person merges;
  ci-status's label steps fail while it is on, and removing it lifts the hold. ci-status reads no
  body or comment text: a person who wants a PR held applies `do-not-merge`.

- **Both lanes review the head.** On a ready PR, the newest `pull_request` run of each caller on the
  head must have a successful status job (`PR Review / Status`, `PR Review Security / Status`;
  the lower-case caller on a head tested before the rename, and `review-status` for `Status` on
  a run from before the job's Title Case name; each counts only as the whole name)
  whose `Apply the hold` step ran. A summary-mode run or
  one with no hold label does not count. A pending, failed, cancelled or skipped review fails with
  the cause named. A lane a kill switch stopped (the switch was on when the review run started)
  fails too: the kill switch pauses review and never waives it. Once it is off, the lost-run
  reconciler re-runs that review run, one lane per head per pass (every 15 minutes), and its
  completion re-runs ci-status; a person on the trusted-actor list can re-run all its jobs sooner.

- It also re-runs a pr-verify run the lanes switch stopped (failed at `Report the kill switch`):
  within 24 hours of its start, and up to `RERUN_WINDOW_DAYS` (30, GitHub's re-run limit) when it
  is the one run that pairs with an open head's newest checks run (started from 1 minute before
  to 15 minutes after it). A re-run runs the `pr-verify.yml` of the main commit the run started
  on, so it posts the head's `pr-verify` status only when that commit has the `report-status`
  job. Past that window, or when the listing of older failures passes 500 runs (the pass says so),
  re-run `ci-status` on each open head with no `pr-verify` status, so pr-verify judges it again;
  when its checks run is past 30 days too, GitHub refuses that re-run, so push to the head. A review
  switch stops no merge of its own: a head with no review is red here, the merge gate holds it
  (`evidence-unbound`), and a head already reviewed needs no further review. To stop merges, set
  the lanes switch.

- No admin bypass exists: the ruleset requires ci-status and the merge queue even for an admin
  merge. Only runs from this repository's head count, never a
  fork's run on the same commit, and a PR whose head is a fork fails as a fork before any run is read. A check-kill-switch job that failed also fails. A review skips a fork and a bot outside the caller's
