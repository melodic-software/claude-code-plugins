# Lane scans and gate rules: unblock triggers

- It lists open, non-draft, same-repository PRs into `main` that GitHub reports as `CONFLICTING`,
  re-querying an `UNKNOWN` PR up to 5 times, 10 s apart.
- It skips a held PR without recording it: `do-not-merge`, or the human-gated label unless
  another lane's escalation put it on (below). The next run after the hold comes off picks it up.
- It skips a PR whose head already has a `pr-unblock / resolve-conflicts` check run from the
  GitHub Actions app, unless that run is a neutral `Skipped: untrusted-trigger`, or a
  `Skipped: awaiting-human` (a skip while held), a limit stop past its reset or a failure, until
  `limits.limit-stops-per-head` of those last three stand on the head. A limit stop is a run whose
  lane-outcome record's `class` is `rate-limit` or `auth` (a refused credential); until it resets the
  dispatcher logs a notice naming the class and the reset time.
- It dispatches `pr-unblock-resolve-conflicts.yml` on `refs/heads/main` for at most 3 PRs per run, lowest number
  first, passing `pr-number` and `dispatcher-run-id`.
- A read that fails holds, whatever GitHub answered. A listing it cannot read dispatches nothing,
  and a PR whose holds or check runs it cannot read is skipped, each with a warning, and the next
  tick reads them again. This holds for every dispatch the run sends, the ones below included,
  with one exception: `fix-ci` dispatches under its caps when it cannot
  read its required run or the head's check runs for a reason other than a `5xx` or a rate limit,
  or when the verifier reader fails. A failed read does not fail the run. A dispatch that failed
  or named no run id, config the run cannot read, or a rate limit (the shared rate guard fails
  the step) still does.
- A hand run or a re-run must be started by a listed human (`check-trusted-trigger` with
  `require-pr: false` and `require-kind: human`). That mode handles no `schedule` event, so a
  re-run of a scheduled run fails; the next tick replaces it.
- With the kill switch on, the run ends green with a notice and dispatches nothing.

In `pr-unblock-resolve-conflicts.yml` no model holds a write token or runs git: `resolve-conflicts-select` (base
code only, read-only token) merges the default branch tip into the head and decides clean,
conflicted or escalate, and posts the `resolve-conflicts` check neutral when no model is needed;
`resolve-conflicts` (a `read` skill in [patch output mode](../pr-run-activity.md#patch-output-mode),
on run-claude-cli with the subscription fallback) resolves a conflicted merge from read-only
context files with no shell; and `apply-conflict-patch` (a script, `mutate-branch`) commits the
merge with the head and the pinned base as parents
([`pr-run-activity.md`](../pr-run-activity.md#prepare-merge-base)).

A trusted human may also dispatch `resolve-conflicts` for a PR GitHub reports as mergeable, to merge
the default branch into a head whose stale base breaks a required check. The select job merges it
the same way when the head is behind, and skips one that already holds the default branch tip,
posting no check, so the dispatcher can still take that head if it later conflicts. The dispatcher
itself still sends only `CONFLICTING` PRs. A PR whose base is not the default branch (a stacked
layer) skips `not-applicable`, clean or conflicting, since every job merges the default branch tip.

GitHub starts no `pull_request` workflow on a PR with a merge conflict, so a conflicted head gets
no CI. When `resolve-conflicts` stops on a reason routed to a failing status (below),
`pr-unblock-resolve-conflicts.yml`'s `report-stop-status` job (a script job with no model, the lane's only
`statuses: write`, on its own `GITHUB_TOKEN`) posts a `failure` commit status with context
`pr-unblock/conflict` on that head; for `unresolved-conflict` it says CI does not run until the
conflicts are resolved. A push that resolves them is a new head, which the status does not reach.
A conflict that clears with the head unchanged (main moved again) leaves the failing status on it
until a push or a person replaces it. An `address-feedback` or `fix-ci` failing status stays too
when a person resolves the threads or gets the checks green on that head: a `pr-unblock` dispatch
of that activity then finds the cause gone and clears it. On a lanes App pull request the
dispatchers start that run themselves: `pr-dispatch-feedback.yml`'s sweep for an
`address-feedback` stop with no unresolved thread left (`sweepStale`), and `pr-unblock-dispatch.yml`
for a `fix-ci` stop whose head's checks all pass (`staleStop`), each while no run of the activity
since the stop is still going and fewer than `SWEEP_HEAD_CAP` (3) have finished leaving it (a
`dispatcher-stale` run, for one, clears nothing; `staleStopHold` in `limit-stop.mjs` holds the
rule for both). On any other pull request a person dispatches it.
