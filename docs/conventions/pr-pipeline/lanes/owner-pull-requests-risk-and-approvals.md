# Owner pull requests: risk and approvals

- Cleared: a review lane that finds at a later head that its earlier inline finding no longer
  applies writes `cleared: <thread root link>` in its summary. The job resolves that thread when
  the lane's newest summary comment (github-actions' own, with the lane's reviewed-head marker)
  names the current head, read every changed file and reports `0 finding(s)`, and the thread's
  root is that lane's bound inline comment. A cleared line anywhere else, or at another head,
  resolves nothing. The rule runs before the person and CRITICAL rules above, so a CRITICAL
  finding may clear, and replies from our own actors (people on the trusted-actor list, the lanes
  App, the review bots) never block it; anyone else's reply does. It re-reads the summary and the
  head just before the resolve, logs `resolved (cleared: <lane> lists it cleared at <head>)`, and
  leaves open any thread whose reviewer text names a `never-clear` term. A review run that leaves
  `pr-dispatch-feedback.yml` no round to send, on an owner PR with a thread this rule would resolve
  (judged with the same `clearable` check and the resolved `lane-cleared`), sends an
  `address-feedback` round with `cleared-head`. Its select step only checks the head and outputs
  `person-opened`; `resolve-feedback-threads` runs when the select's head equals `cleared-head`,
  and no other job does. The dispatcher and the round both run main's code (`workflow_run` and
  `workflow_dispatch` on `refs/heads/main`).

- No pass-only round goes to an owner PR: a person-opened PR gets no fail-note threads
  (`verify-notes.mjs`).

The push is the power fix-ci already holds on an adopted PR, under the same idle rule; the one
grant the lane gains is `resolve-feedback-threads`' `mutate-branch`, used only to resolve.

The reviewer bot is `claude[bot]`, a review bot listed in [`review-threads`](../operations/review-threads.md), or
`github-actions[bot]` on a comment whose last non-blank line is a review lane's
`claude-lane: <lane>` footer, as ci-workflows' `pr-review-cli.yml` posts its findings; the review
holding the thread's first comment must be that comment's author's own.

A fix request is a reply by a person on the trusted-actor list who holds write or admin
permission on the repository, never edited, or last edited by a person on that list, with a line that starts with
`PR-fix lane: please fix this finding`, in any letter case, outside a fenced code block (a quoted
`>` line never matches). On a thread the lanes App never commented on, one fix request after the
reviewer bot's finding makes the thread one `address-feedback` works, as long as every other
comment is the reviewer bot's or a trusted person's; their comments from the first fix request on
are direction. A thread such a person opened is worked the same way: their own fix request in it,
first comment or a later one, asks the lane to fix what it names (a failing check, say, on a PR
no review bot commented on), so the lane works it instead of stopping with `feedback-untaken-threads`.
A thread anyone else opened, or one without a fix request, is left alone. Such a
thread, and one a trusted person answered after the lane escalated it, is
worked even when its review is on an earlier head than the one the reviewed-head markers name.
On a lanes App PR, the next half-hourly tick picks up a fix request on an unresolved thread the
reviewer bot opened: each scheduled `pr-unblock-dispatch.yml` run's completion starts
`pr-dispatch-feedback.yml`, whose sweep decides each such head ahead of the heads it retries, within its cap of five a tick.
The request must be newer than the head's newest `pr-unblock / address-feedback` check run; check
runs that started before it stop counting for that dispatch, except a limit stop, which keeps its
reset hold. Each request is sent once, a head with three rounds or releasing skips is not sent, and
`dispatchFeedback` re-checks every other condition. This sweep does not take a fix request in a
thread a trusted person opened or on an owner PR.
