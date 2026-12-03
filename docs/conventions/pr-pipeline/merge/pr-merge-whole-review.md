# The pr-merge lane: whole-review requests

Whole-review request (`babysit_whole_review.py`): when a lane or adopted pull request passes every other gate
and its only risk reasons are open findings a clean whole review of the head would close (no review
of that head reported a finding or was whole, and no lane thread is unresolved), `review-path:` holds
that such findings on the security lane keep standing, or `evidence-unbound:<lane>` with the unbound
reason `rerun-not-allowed` (the new run's first attempt binds where the re-run did not) or
`base-retargeted` (a lane binds only on runs created after the newest base change, so a new run
reviews against the new base; no other unbound reason requests one), the gate writes a
`Whole review requested at head` line into its reasons comment, then converts the pull request to a
draft and marks it ready with the lane token, so `ready_for_review` runs both review lanes whole.
That event also re-runs `pr-require-checks.yml`, `pr-test-platforms.yml` and pr-merge itself. The
line, stamped with the time it was written, is kept on every rewrite, so a head is toggled once. A pull
request is toggled at most twice, counted from those lines and from the lane token's conversions to draft on
its timeline, which the lane token cannot delete as it can edit the comment; past that, or with the timeline
unread, it waits for a person. A run toggles at most one
pull request, and only while fewer than 35 jobs are running or queued and the lane token and the job token
each have 30% of every rate-limit bucket's hourly limit left; a pull request refused on one of those limits leaves the
run's toggle to the next candidate. An escalated comment is not toggled. Each toggle logs
`::notice::pr-merge whole-review-toggle pr=<n> head=<sha>`. A draft a run left between the two
writes is marked ready by the next run, only when the lane token made its newest conversion to draft within ten minutes after a record's time;
a draft a person made stays one.

While `merge.report-only` is true and `merge.dependabot.mode` is not `enforce`, the workflow starts
no full CI run either; its summary says whether it would have.

The workflow's gate loop starts no further candidate once it has run `merge.gate-budget-minutes`
(absent: no budget); the candidate in progress finishes first, so the budget never stops a gate
between its check and its enqueue. One candidate's gate reads for at most
`merge.gate-candidate-minutes` (absent: no limit): past it the gate starts no further read and the
candidate is reported `unknown:candidate-deadline`, never ready, while a write already started
finishes; the loop goes on to the next candidate. The first candidate a run stops so is recorded in
the cursor as deferred, and the next run gates it first under the longer
`merge.gate-deferred-minutes` (absent: no limit), so a pull request whose gate always runs past the
limit still gets a longer gate. One stopped at that ceiling too gets a warning annotation naming it
and goes back to the capped rotation, never deferred again. Each run starts after the last candidate the previous loop
reached and wraps round to the lowest PR number, so every candidate is reached across runs. The
position is the `pr-merge-gate-cursor` artifact, read only from a scheduled or hand-started
`pr-merge.yml` run on the default branch, found through that workflow's run list; it sets the order
and never a verdict.
