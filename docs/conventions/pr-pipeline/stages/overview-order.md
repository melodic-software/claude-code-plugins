# Pipeline stages: order

A PR moves through these stages in order. Stages are named, never numbered, so a new stage needs
no renumbering.

| Stage | What happens | Starts on |
|---|---|---|
| `intake` | Issues are triaged into work items. | issue events |
| `admit` | An issue whose blockers closed has its Work status set to `agent-ready` (`work-unblock`). | an issue closing, and a sweep |
| `build` | An agent works one issue whose Work status is `agent-ready` to a PR opened ready, or hands it back ([Issue mode](../pr-run-activity.md#issue-mode)); locally, the implementer writes the change and may push draft checkpoints at any time. | Work status set to `agent-ready`, or the implementer |
| `refine` | Behavior-preserving changes that make the PR review-ready: simplify, tidy, docs and format fixes. One push at the end. | ready (or opened ready) |
| `review` | The AI review lanes review the refined commit. | a ready head |
| `fix` | Take the action that unblocks a PR: resolve conflicts with the base branch, fix failing CI, address review feedback, review a Dependabot update, or sync shared copies. | see [Lanes](../README.md) |
| `verify` | Checks and outcome verification on the head. A failed mechanical gate cancels the running judgment lanes, and `pr-require-checks` aggregates the results into `ci-status`. | see [Lanes](../README.md) |
| `merge` | Merge, within the configured rung. | final check green, or a hold removed |
| `post-merge` | Check the default branch after a merge. | push to the default branch |

`maintenance` and `upstream` are scheduled producers, not steps in a PR's path. They file work
into `intake`. `hold` is a stage no lane has yet.

An answered issue re-enters `intake` through [`intake-reenter.yml`](../../../../.github/workflows/intake-reenter.yml), a scripted workflow with no
model. On a new comment on an open issue, not a pull request, it acts on an issue whose Work status
is `needs-owner-decision` and whose comment is a decision (first line `**Decision recorded.**`, by a
human on the trusted-actors list, not posted through an App, unedited or last edited by a listed
human), one at `confirmed` whose comment is such a decision, whether admission parked it there or a
person confirmed it, or one at `needs-reporter-info` whose comment is by the issue's author or a
listed human. It sets Work status to `needs-triage`. A decision on an issue whose Work status is
`needs-human` re-enters nothing and gets one reply from `github-actions[bot]` saying how a listed
human releases the hold. A listed human's comment whose first line opens with "decision recorded" in any other case or
punctuation, and that answered nothing else, gets one reply naming the exact first line. Each reply
opens with a marker (`<!-- intake-reenter:needs-human-decision -->`,
`<!-- intake-reenter:decision-form -->`) and is posted once per issue. A listed human's change of the Work
status field from a hold state to none or `needs-triage` re-enters it too: the claim is a comment marked with the field
event that left the hold, which a re-run of that release finds, and the field is set to
`needs-triage` before the dispatch when the release left it empty. It dispatches
`intake-triage.yml` once only when the issue's author is one intake admits on open (a listed human
or the lanes App); any other issue waits in `needs-triage` for a person, so an outside author
cannot start a model run with each reply. A dispatch skips the born-triaged check. On an answer,
the move off the answered state is the claim: a second answer finds `needs-triage` and dispatches
nothing. A blocker stops blocking once it is a pull request
merged in this repository, or an issue closed, for any reason, by a listed human or, in this
repository only, a merge (owner decision Q95, `blockerDone` in `.github/scripts/intake-triage/admit.mjs`):
the lanes follow that rule, not the work-items tracker's `blocked_by_count`, which still counts a
won't-do close. When a blocker of an issue admission parked at `confirmed` closes after it parked,
`work-unblock` posts a hand-back comment and sets its Work status to `needs-triage` instead of
admitting it, and the hourly triage sweep sends it back to intake. A milestone in
`admission-rules.json`'s `cordoned-milestones` keeps an issue parked. intake-reenter never sets
`agent-ready`, and it holds the job's own `GITHUB_TOKEN` (`actions: write`, `contents: read`, `issues: write`), never a lanes App token.
