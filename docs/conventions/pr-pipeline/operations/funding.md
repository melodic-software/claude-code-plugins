# Funding

Each Claude lane's runs are paid by one funding role. There are seven: `reviews` for both review
lanes, `issue-lane`, `intake`, `pr-unblock`, `pr-verify`, `maintenance` for the eval lane, and
`automations`, the default for any lane without a dedicated role. Roles divide the work and the
budget across accounts, so each has its own rate limits and credits; the account behind a role can
be swapped. A role's secrets are `<ROLE>_CLAUDE_API_KEY` and
`<ROLE>_CLAUDE_CODE_OAUTH_TOKEN`, the role upper-snake, so `issue-lane` gives `ISSUE_LANE_`.

[`.github/lane-funding.json`](../../../../.github/lane-funding.json) is the source of truth: each
role's secrets, whether it is keyed, and each lane's workflow, job, launcher, triggers, gate, and
the secrets its job reads. `callers.test.mjs` in `.github/actions/resolve-config/` fails when a
job that reads a Claude secret is missing from the catalog, reads secrets other than those
listed or another role's, or passes a `role:` other than its own, and when a job that holds one under
`pull_request_target`, `issues` or `workflow_run` shows no author gate (check-trusted-trigger in a
job it needs, or the intake reusable's `allowed-author-ids`) or same-repo gate.

Only a lane on ci-workflows' `run-claude-cli` action gets an API key, so only a role with such a
lane is keyed; claude-code-action runs take the OAuth token alone, since they are not paid from
API credits. On `run-claude-cli` the key runs first and the subscription token only after the key
leg hands off (`run-claude-cli`'s `handoff` output: a credit stop, or class `auth` with API status
401 or 402; a 403 hands nothing off). `pr-verify` holds one credential per job: `check-intent`
runs on the key, and `check-intent-subscription` runs on the token, on a new runner, only after
`check-intent`'s handoff with no permission denial or when the key is empty; its lane record is
`pr-verify` with `fallback-reason` `credit-stop`, `auth` or `no-key`. With the org secret
`FALLBACK_CLAUDE_CODE_OAUTH_TOKEN` set, the subscription leg hands off once more (a limit stop, a
credit stop, or a 401 or 402) with no permission denial, and `check-intent-fallback` judges on
that token on a third runner, recording `fallback-reason` `limit-stop`, `credit-stop` or `auth`;
with it empty, the subscription leg is the last. The lane sweep's judge, on the `automations`
role, has the same three legs per unit (`assess-units`, `assess-units-subscription`, `assess-units-fallback`), each
started by a route job from the previous leg's handoff markers
([The lane sweep](lane-sweep-cadence.md)). The read runner's callers
do the same in two calls, the second started by a job that reads this run's jobs: `pr-unblock`'s
and `pr-refine`'s lanes, and `issue-lane`'s `resolve-issue` and `resolve-issue-subscription`
([pr-run-activity.md, Issue mode](../pr-run-activity.md#issue-mode)), and with
`FALLBACK_CLAUDE_CODE_OAUTH_TOKEN` set, a third call on that token after the second hands off
([Two calls on one credential each](../pr-run-activity.md#two-calls-on-one-credential-each)). Each lane's workflow names
its role as a literal, and the runner policy admits it. A lane on pr-run-activity-write.yml passes
its role as the `role` input, and the lane record names that role's token as the run's credential.
