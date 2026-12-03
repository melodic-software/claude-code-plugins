# The local babysit lane: recovery and caps

- `<!-- red-main-revert culprit=<sha> -->`, through that commit's `(#N)` subject. Every canary push
  run, whatever it concluded and on every attempt, reads every commit the push brought, a
  merge-queue batch included: main's first-parent range since the previous canary push run's head,
  at most 20 commits, and the newest 20 when that head cannot be read or is not on the push's
  history, read from main's full history. A revert commit any revert record already lists, in any
  state, is skipped, so a commit is filed once and never again after a person closes its record. A
  reverted commit whose pull request cannot be read is an unproven revert and files the record. The wrapper finds these issues by author (the agent identity
  or `github-actions[bot]`), so removing the marker or the label does not clear one. When `post-merge-file-demotion-issues.yml` proves
  that no merge the failing run covers was enqueued by the agent identity, it files a
  post-merge-failure record instead, first line `<!-- post-merge-failure sha=<S> signal=<name> -->`,
  labeled as a record of its signal is: a full-run one carries no label unless a failing check got
  no fix issue (over the cap or outside the charset), since its fix issues fix main, and a canary one is labeled `needs-human` on purpose, since a canary files no fix issue and
  nothing else clears it. That record does not hold the rung off.

- With a new record of either kind, the alert files one fix issue per newly failing check, at
  most 5 per run (an overflow line on the record says when more failed, and labels that record

- `needs-human`, as does a failing name outside the fix-issue charset), first line

- `<!-- post-merge-fix check=<name> -->`, in fixed text only (the failing job's name, the SHA, the run
  link, the merge range and the record's number, never an annotation title), with no label, locks it,
  and dispatches intake triage for each; a fix issue that could not be filed, locked, reopened
  or sent is named in a comment on the record. A check
  whose fix issue was closed reopens that issue with a comment naming the new range, keeping

- `agent-ready` and sending it to intake triage no second time, so a repeat goes straight back to
  agents (a first failure still waits for the owner's ratification). That reopen starts no run, so
  work-unblock's sweep clears Work status and sets `agent-ready` again with the lanes App token, once per
  recurrence comment, unless the issue is held or has an open lane PR or a lane run in flight; one closed
  as not planned or duplicate stays closed and mutes the check. Closing a fix issue releases
  nothing on the record.

- **Opt-in label.** `merge: agent-allowed` makes a pull request eligible; it does not make it safe,
  and the diff risk score still decides. It counts only when a human added it last and the pull
  request body was not edited afterwards.

- **Narrow path floor.** A set of globs, each with a class: `diff_risk.FLOOR_CLASSES`, the paths
  every consumer shares, joined to the repository's `merge.diff-check.floor-paths` rows
  (`glob`, `class`, and on a `gate` row an optional `author-lift: false`, which keeps the row with a
  person). A row can add to the floor and never drop or loosen a built-in row, and a row the loader
  cannot use turns the rung off. `scripts/sync-hold-floor.py` writes the joined table's copies into

- `merge-holds.mjs` `HOLD_PATH_CLASSES`, the review callers' `hold-paths` and ci-status's

- `hold_patterns`, and `test_merge_holds_sync.py` runs its `--check` (owner decisions

- Q-FLOOR (B),
  [Q-ENFORCE (A)](https://github.com/melodic-software/claude-code-plugins/pull/9826#issuecomment-6401599691)
  and Q26 option B). The floor matches case-insensitively whatever `high-path-floor` says, while

- `merge.diff-check.path-holds` is true (owner decision Q15 turns it off here):
  - `trust`, a person merges it: `.github/actions/request-lane-token/**`, which mints the lanes

- App token, `.github/actions/resolve-config/**`, whose code the token broker runs from main in
    its signer process with `effect-grants.json`, `lane-rules.json` and `activity-rules.json`,
    which scope each lane token, `docs/conventions/pr-pipeline.yaml`, whose activity `effect:`
    values and lane slots the broker reads, `.github/actions/check-trusted-trigger/**` with the

- GitHub client it loads (`.github/scripts/lib/github-client.mjs`),

- `.github/actions/check-kill-switch/**`, whose output writer both actions use, `**/CODEOWNERS`,

- `**/.gitmodules`, and the code that computes the author lift and the hold tables:

- `babysit_merge.py`, `babysit_merge_policy.py`, `diff_risk.py` and

- `babysit_review_evidence.py`, which compute the security review's clear condition,
