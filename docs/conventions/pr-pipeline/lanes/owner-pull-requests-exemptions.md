# Owner pull requests: exemptions

CI `fix-docs` runs on every pull request not tidied in its own run. That narrows the D100 floor
([#7576](https://github.com/melodic-software/claude-code-plugins/issues/7576), CI `fix-docs` off),
by the owner's approval, verbatim: "Approve D100 reversal: CI fix-docs on for PRs not tidied in
their own run ([#13818](https://github.com/melodic-software/claude-code-plugins/issues/13818))".
It skips a `work-resolve-issue` pull request whose head is still the lane run's one API commit and
whose change is within the tidy cutoffs; D100 stays a fixed floor for that skip, which may only be
tightened. The skip reads the base config's tidy cutoffs when it dispatches, not the ones the
lane run used.
`limits.fix-docs-per-run` is `2` here; each event offers one pull request, so any value from `1`
up turns its dispatch on. At `0` the dispatcher logs
`fix-docs is off (fix-docs-per-run: 0)`, sends nothing and makes no GitHub call for it.

Only `pr-unblock-dispatch.yml`'s `refine` job dispatches `pr-refine.yml`'s `fix-docs`, on the
pull request's own `pull_request_target` event (`refine-event-dispatch.mjs`); a push to the
default branch, the half-hourly tick and a hand run of the dispatcher start none. It dispatches
once per pull request: one GraphQL query, its `rateLimit.cost` logged, reads that pull request,
and it keeps it when it is a non-draft, same-repository one into `main` whose event the lanes App or a listed human
sent (a pull request whose events come only from other senders gets no fix-docs), except Dependabot (account
49699333, whose own rebases a lane commit stops), the release App (337859524) and the
standards-sync App (300666570), whose files are generated or synced, and `work-resolve-issue`
PRs tidied in their own run (within the tidy cutoffs): the lanes App's on a lane branch
(`work-resolve-issue/issue-<n>-<run>-<attempt>`) whose one commit is the App's API
commit (a valid signature, the App as author, GitHub as committer), and whose change is within
`resolve-issue`'s `tidy.cutoffs` in the base config, read from the PR's file count, added plus
removed lines, changed paths and their areas as the [`tidy` entry](../activities/definitions-fields.md) defines them. A
lane PR with any other commit (a later push its tidy never saw), over any cutoff, or whose file
list is cut off, was not tidied and is kept, and so are the lanes
App's other PRs and a person's PR on a branch with a lane name. An author with no account id is
skipped. It keeps
one with no `do-not-merge` or `needs-human`
label (a lane escalation's aside, as above), that changes at least one `.md` file, and whose head has no `pr-refine / fix-docs` or
`pr-unblock / fix-docs` (the lane `fix-docs` ran in before) check run from the GitHub Actions
app. One
more query reads the check runs on its last 50 commits, and a PR with a `fix-docs` run on any of
them is skipped for good. A
run older than 50 commits, or a force-push that dropped its commit, costs one more run. It sends
none for a PR whose `fix-docs` run is still queued or going, and the run id joins the
dispatched-run record. A PR this run skips (a read that failed, a sender neither the lanes App
nor a listed human, a re-run) waits for its next event.

A `fix-docs` run whose run job emits an empty head posts no check (`post-decline: false`). The
event dispatcher reads and saves no dispatch record, so the per-head cap of
`limits.limit-stops-per-head` record-broker-allow runs that posted no check holds only within one
run, where it never binds: each event starts at most one run, and a new head arrives as a new
event.

A completed `fix-docs` run ends the PR too, check or not, unless it says nothing about the PR. One
lost run gets another dispatch. So do fewer than `limits.limit-stops-per-head` runs that went red or
held on a failed `handoff-evidence.sh` read or an unread PR head, the PR's next event being the probe: red
alone cannot tell a read that failed from a broker that refused, so the count is what ends a
refusal, and an outage past that many runs still ends the PR. A held run ends green, so the
dispatcher reads the jobs of each green run it finds for a candidate: a leg that handed off, whose
handoff job succeeded, with no next leg started, is a held run, and so is a run whose
`fix-docs-head-held` job succeeded, which runs only when `select-passes` could not read the head
or the human-gated hold, or the plan could not read the changed files. A
run whose jobs cannot be read holds the PR for its next event.
