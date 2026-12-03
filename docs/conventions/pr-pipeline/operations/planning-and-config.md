# Planning lane work and changing this config

Size the process to the change:

- A sub-topic of lane work gets a one-page plan.
- Run `/planning:design`, the plan review and `/planning:devils-advocate` only for a change that
  moves a trust boundary.
- Record an ADR only for a trust-boundary or irreversible choice; `/architecture:adr`'s
  admission test still applies, and a reversible choice goes in the PR body.
- When the owner pre-approved the recommended options, stop only on the items the owner reserved.

## Changing this config

The config file is a lane-power file, like the trusted-actor list and any change to a lane's
permissions, tokens or triggers. A change to it goes through review and `ci-status`, and the
merge lane's cost hold (an edit to more than comments, a `description` or a `title` waits for a
cited owner decision); no rule requires a human to merge it.

A pull request that changes a lane and lists a not-verified item that could stop the lane from
running checks that item live before it merges. An item only a merged run can exercise, such as
a changed workflow that runs from the base branch, merges only once a tracked issue names the
check and its owner; a line in the pull request body does not count. Evidence: melodic-software/ci-workflows#755 listed its
intake author gate as "unverified, fails closed", merged, and skipped every intake run here
(melodic-software/ci-workflows#772).

### Testing a lane change from its branch

A workflow that declares `workflow_dispatch` can be run from the pull request's branch by an
account on the trusted-actor list:

```bash
gh workflow run <workflow>.yml -R melodic-software/claude-code-plugins --ref <branch> -f <input>=<value>
```

GitHub runs the workflow file as it is on `<branch>`
([Manually running a workflow](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow)),
and `gh run list -R melodic-software/claude-code-plugins --workflow <workflow>.yml --branch <branch>`
finds the run. Read its result against three limits before counting it as evidence:

- Only the workflow file comes from the branch. A lane checks out the default branch's tip at
  `.base` and runs its local actions and scripts from there (for example `pr-verify.yml`, "Check
  out the default branch tip"), so a change to `.github/actions/` or `.github/scripts/` does not
  run; its tests are its evidence.
- A lane that mints a lanes token is refused `workflow-modified` while its own workflow file or
  `pr-run-activity-write.yml` differs from the default branch
  ([request-lane-token](../../../../.github/actions/request-lane-token/README.md#a-workflow-file-the-pr-changes)),
  so for such a lane the run proves only the steps before the mint.
- A run a dispatcher sends must name the default branch as its ref
  ([check-trusted-trigger](../../../../.github/actions/check-trusted-trigger/README.md#rules)), so a
  branch run tests the dispatcher or the lane started by hand, never the pair.

What a branch run cannot reach is the merged-run case in the paragraph above.

The lanes token broker in azure-iac parses each caller's config with the resolve-config modules it
loads from claude-code-plugins' `main`, whichever repository calls, so a change to `resolve.mjs` or
a module it imports needs no azure-iac change. These still pair with an azure-iac deploy:

- resolve-config's `package.json` or `package-lock.json`: the broker imports `ajv` and `yaml` from
  its own deployment and denies every token as `config-invalid` while `main`'s two files differ
  from the deployed ones. The pull request carries the body line
  `Broker deploy: melodic-software/azure-iac#<n>`, naming the azure-iac pull request that moves the
  broker to them; `ci-status` fails it otherwise (the `BROKER_PATHS` value of `ci-status`'s
  "Require a broker deploy PR for a resolve-config dependency change" step in
  `.github/workflows/pr-require-checks.yml`).
- A file `loadConfig` comes to need, a new export the broker calls, a module outside
  `.github/actions/resolve-config`, or an import form the broker's loader does not walk:
  [`broker-vendoring.test.mjs`](../../../../.github/actions/resolve-config/broker-vendoring.test.mjs)
  fails on each against its copy of the broker's lists.
