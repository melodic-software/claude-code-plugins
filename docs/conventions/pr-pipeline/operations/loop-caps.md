# Loop caps

One counter per PR, in the findings store, is shared by every lane. After `loop.review-rounds`
full review rounds, one more high-severity-only pass runs; if it still has findings, the PR
escalates. Once `loop.review-rounds` of the address-feedback activity's rounds have run, a
write-access trusted person's fix request on a thread after the newest round runs one more round,
on the requested threads only. With no such request, a security lane finding rated `CRITICAL` (or
with no rating the lane reads), a pr-verify note or listed review bot's finding a trusted person
directed, a listed review bot's finding on a head the security lane held as `CRITICAL`, a
`claude[bot]` finding whose own text names the security lane and a `CRITICAL` rating or none, or
a person's `needs-human` hold hands the PR to a person; any other finding, a security lane
`IMPORTANT` or `SUGGESTION`, a listed review bot's finding, any other `claude[bot]` finding (ruled
as the code lane's, since a footer in its text is model text, not a review lane's) and an
undirected pr-verify note included, goes to one fresh fixer round, a new session like
every round, whose preamble carries a fixed brief: fix each finding in code and never weaken a
test or check to close one. That is the last automatic round: once it has run, no sweep, schedule
or dispatch starts another. The next select fails the head as
`feedback-verifier-open` when only pr-verify notes are open, else as `feedback-not-converging`, a
comment that names the open threads. A round cap is a lane bound, not
an intent question, and pr-verify's FAIL already holds the merge until it passes a later head. Removing the label alone does not resume it, since
the rounds already run still count: a person resolves the open threads, or a write-access fix
request still gets its own round, as the comment's resume steps say. The round marker and the neutral checks show `round <N> of max
<M>`, where M is `loop.review-rounds` plus the fresh fixer's round. The default is 2; this
repository's value is in `docs/conventions/pr-pipeline.yaml` `loop`. `loop.findings-after-first-review`
sets what a CI review lane reports on a head after the first one it reviewed whole: `blocking-only`
(the default) reports blocking findings only, `all` reports every finding on every head. The lane's
prior-findings step reads it from the default branch's `docs/conventions/pr-pipeline.yaml`; an
absent or unread value is `blocking-only`. Separately, after `loop.no-progress` lane runs in a row that change nothing, the PR
escalates. `loop.fix-ci-rounds` (default 3, at most 10) is the number of fix-ci commits the lanes
App may push to one PR; the next fix-ci run hands it to a person before any model turn.
