# Dependabot pull requests: escalation and merge

- **Majors.** `merge.dependabot.majors` decides a pull request with a major update, or with an
  update whose version cannot be read (a SHA pin, an unparsed title): `hold` (the default, and any
  value but `review`) refuses it with the reason `dependabot-major-held:<names>`, an unreadable
  entry written `<name>(unreadable)` (`updates(unreadable)` when no update reads), whatever the
  review verdict says; when the title and the commit metadata disagree, every update is held,
  written `<name>(disagree)` unless it is already major or unreadable. The lane escalates every
  held pull request once, as for a verifier refusal below: one upserted
  `<!-- babysit-merge-dependabot-major -->` comment, whose first line is the attended queue's
  `<!-- work-items:escalation lane=pr-merge kind=escalated -->` marker so
  `/work-items:attend-queue` lists it, then the tracker's human-gated role label, so
  a person merges it. `review` leaves it tier `review`, merged on the verdict above. When the
  head moves, `clear-escalations.mjs` removes that label like pr-merge's other escalations, so
  the new head is judged afresh.

The class is `babysit_dependabot.py` beside the wrapper. Auto-merge armed with `GITHUB_TOKEN` is not used: GitHub's
[`GITHUB_TOKEN` page](https://docs.github.com/en/actions/concepts/security/github_token) says
"events triggered by the `GITHUB_TOKEN` will not create a new workflow run" (`workflow_dispatch`,
`repository_dispatch` and some `pull_request` events excepted, not `merge_group`), so the queue
entry such an arm makes never gets its `ci-status` run and never lands (#6717, #7512).

`.github/workflows/pr-merge.yml` runs the lane's `merge-pr` activity with no model and no head
checkout. A label coming off a PR, a manual dispatch and a schedule every 30 minutes each only
wake it; it lists the candidates from the API and runs the gate on each under the lanes App token
the broker mints for that file on `main`. A body or ready change on a PR, or a finished `ci-status`
or review run, is picked up by the next scheduled run, not by a wake-up of its own: runs are
serialized, and the triggers must start them more slowly than they finish to stay under GitHub's
cap on queued runs. The one exception is a pass verdict, which wakes only the enable-auto-merge
job for that pull request (the PR-scoped dispatch above); the merge job does not run on it.

After the gate, a `report-gate-checks` job of its own writes each candidate's verdict on its head as one
`pr-merge / gate` check run with its `GITHUB_TOKEN`, from the gate's rows the merge job hands it as
an artifact. Only that job holds `checks: write`, since main's ruleset requires `ci-status` from
the same GitHub Actions app and a token with that permission could pass it; the merge job keeps
`checks: read` and the lane token holds no Checks permission. The check is:
neutral and titled with the top refusal, the gate's reason or else its first blocker, with the
blockers in the summary; success once enqueued or merged, only over a refusal already on show. It
reads the heads' existing check runs in one GraphQL query per 50 candidates and writes only where
the title or conclusion changed, so an unchanged sweep writes nothing; the step logs one line of
written and unchanged counts per sweep. The same query reads each candidate pull request's current
head (`pull-requests: read`, the job's only other permission besides `contents: read`), and a row
whose head differs gets no write. A pull request the read reports `NOT_FOUND` (deleted or
transferred) skips only its own row; any other GraphQL error leaves that read's 50 candidates
unwritten and fails the step. It reads and rewrites only check runs carrying its own
external id, since every workflow's `GITHUB_TOKEN` posts as the same GitHub Actions app. The check
is display-only: it is never required and is not part of `ci-status`, and the gate reads neutral as
passing, so it holds no merge. Not while `merge.report-only` is true.
