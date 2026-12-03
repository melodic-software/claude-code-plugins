# Owner pull requests: fallback and audit

The same `pr-unblock-dispatch.yml` run starts `fix-ci`, after the conflict and Dependabot dispatches: one GraphQL query per page of 50 open pull requests, its `rateLimit.cost` logged, lists the non-draft, same-repository ones into `main` that the lanes App opened (by bot id), or that a trusted actor opened ([`adoption`](../operations/adoption-onboarding.md); a person's once idle), with no `do-not-merge`, `needs-human` or tracker human-gated label (one another lane's escalation put on aside, as above), whose head's `ci-lanes` commit status from `github-actions[bot]` is `failure` or `error`: the lanes' verdict ci-status records, not ci-status itself, which also fails on a hold, a pending review or the PR contract, none of which a CI fix mends. It dispatches those whose head has no `pr-unblock / fix-ci` run yet (an untrusted-trigger skip or a skip while held aside), or only failed ones and `Skipped: not-applicable` or `Skipped: stop-resolved` ones (no failing check found), fewer than `limits.limit-stops-per-head` of them, and since the base tip was committed (the same query reads it) no such skip and at most `limits.fix-ci-restarts` failed ones; a new head starts with none. No `fix-ci` run for the PR may still be queued or going, and it sends at most `limits.fix-ci-per-run` per run, lowest number first. Their run ids join the dispatched-runs record. The dispatcher job's concurrency group cancels a run in progress, so a burst of pushes ends in one listing.

A head that fails only on what main already fixed gets main merged in, not a model round. When the
head is behind main's tip (one compare read) and every failing check `fix-ci-context` would hand
the fixer ended `success` on that tip and `failure` or `timed_out` on the compare's merge base (one
check-runs read each), `fix-ci-context` merges the tip into a
checkout of the head with `prepare.sh` (the `merge-base` scripts, base code, read-only token).
A clean merge skips the model calls (`pr-unblock / fix-ci` posts `Skipped: no-model-turn`), and
`apply-base-merge` pushes it through `patch-rules.json`'s `merge-base` row with no patch, as a
`Lane-Activity: pr-unblock/fix-ci` commit that counts toward `loop.fix-ci-rounds`. That row's
`workflow-staged` refusal, for a merge that would push the pull request's own `.github/workflows/`
changes, escalates as it does for resolve-conflicts. A merge that conflicts or escalates, a merge
step that fails, a failed read, or a head that already carries the `no-model-turn` check runs the
fixer as before, on the same context. So does a check that passed on the merge base or has no
completed run there: main's tip lacks the pull request's change, so a failure the pull request
causes passes there too. After a base merge the next head's merge base is the main commit it took,
where the check passed, so a later head never takes a second merge for the same failure.

`pr-refine`'s `fix-docs` runs the same way in three jobs of `pr-refine.yml`: `fix-docs` (a
`read` skill in patch output mode with no prepare mode, on run-claude-cli with the pr-unblock
role's API key) runs `ai-slop:audit fix` on the PR's changed Markdown files;
`fix-docs-subscription` runs the same on the role's OAuth token, only when `fix-docs-handoff`'s
read of this run's jobs shows the broker allowed `fix-docs` and `fix-docs` posted no check, as a
credit stop or an empty key leaves it; and `apply-docs-patch` runs the `apply-patch` activity on a `written` patch,
pushing it as one commit under `patch-rules.json`'s `docs` row (`patch-prepare: docs`), which
admits only markdown and refuses the universal set, any path under a `skills/` directory, any
`SKILL.md` and more than 300 paths. No change is the common case, so an
`empty` patch runs no push job. `pr-refine.yml` has no escalation job: a refused or
unappliable patch posts the `pr-refine / apply-patch` check neutral `awaiting-human` and labels
nothing. Every job trusts the default branch tip (`trusted-base: default-tip`). `fix-docs` routes
to the `docs-fix` profile ([Models](../operations/models-routing.md)).
