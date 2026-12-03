# The pr-merge lane: eligibility

The same wrapper run with `--unattended --authority pr-merge` is the pr-merge lane's gate. It needs
`merge.authority: pr-merge` and `merge.agent-identity` at the base and at the default branch
head, and keeps every read above
except six:

- **Eligibility.** Not a fork or a dependency manager's pull request, opened by

- `merge.agent-identity` (the lanes App) or adopted, exactly one linked issue in this repository,
  and a diff where no path, either side of a rename, matches `merge.diff-check.denied-paths`. The
  linked issue is the closing issue (`closingIssuesReferences`), or, for a pull request with no
  closing issue at all, the one issue its body's `Refs: #<n>` lines name (owner decision
  2026-10-23: "why would we limit this? Seems like useless friction for now?"). A `Refs:` line
  counts only as a plain `Refs: #<n>` from the first column, outside an HTML comment and a fenced
  code block; a `Refs:` line in any other form (another repository's issue, a URL, two issues, any
  other case) refuses `refs-line-not-plain`, two or more issues refuse `refs-issues:<n>`, and a
  number that is a pull request, or names nothing (GitHub's NOT_FOUND, a typo), refuses

- `refs-not-an-issue`. A closing issue always wins, and the

- `Refs:` issue is read with the same fields, so the cost decision, the verifier verdict, the
  enqueue recheck and the worker tier's class, provenance and claim checks read it as they read a
  closing issue. Nothing closes it on merge: GitHub closes only on a closing keyword, and the lane
  closes no issue. Such a pull request is class C2, as a

- Dependabot pull request is: no `work-class:` label is read, on the issue or the pull request,
  and the diff-derived C2 checks of the risk score still apply. No opt-in label or lane claim is
  read. No linked issue, or more than one closing issue, refuses (`linked-issues:<n>`); right
  before the enqueue the linked issue is read again and a different one refuses
  (`closing-issue-changed:<was>><now>`). The linked issue also refuses, at eligibility and again
  before the enqueue, while it carries a label from resolve-issue's

- `activities.resolve-issue.applies-when.labels-absent` (`closing-issue-held:<label>`), the one
  list of labels a person decides an issue on; with no such list, the tracker's human-gated role
  label holds it, and an issue label set or hold label that cannot be read refuses. A person
  clears the hold by removing the label. An edit to the issue after admission is the verifier's
  (`verify:spec-changed`), not a second check here. A pull request into any branch but the default refuses

- `base-not-default:<ref>`, read at eligibility and again before the enqueue; any read that fails
  refuses. An adopted pull request (owner decisions Q22 and 2026-10-22, [Adoption](../operations/adoption-onboarding.md)) is
  one a `User` or `Bot` on the trusted-actor list opened, matched by account id, never by
  login, that is not a draft, and, for a `User`, whose newest activity and head commit
  committer date are both at least `adoption.idle-hours` old (absent adopts nothing; an unreadable
  date is not idle; a value that is not a whole number from 1 to 720 adopts nothing), the setting
  and the list read at the default branch head,
  and that no hold applies to: the `do-not-merge` label or the
  tracker's human-gated role label as `docs/conventions/work-items.yaml` binds it. Its activity is the newest of its opening, the head's arrival (the newest GitHub

- Actions check suite for the head commit on its branch, since a commit's dates are its
  pusher's; a `pull_request` workflow run that a label or title edit starts adds such a suite, so
  any account's label change there also delays adoption, never grants it), and each comment, review, inline review comment, label change, title edit, review
  request, ready for review, reopen or force push whose actor id is on the trusted-actor list,
  the lanes App
  and Dependabot left out, at its newest time, a comment's edit included (`trusted_activity`).
