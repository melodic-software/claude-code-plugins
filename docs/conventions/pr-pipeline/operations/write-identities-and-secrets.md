# Write identities and Claude secrets

Which GitHub identity each workflow in `.github/workflows/` writes as. GitHub's rule on which
`GITHUB_TOKEN` events start workflow runs is on its
[`GITHUB_TOKEN` page](https://docs.github.com/en/actions/concepts/security/github_token#when-github_token-triggers-workflow-runs).

| Identity | Workflows | Why |
|---|---|---|
| `GITHUB_TOKEN` (`github-actions[bot]`) | every workflow not named below, and the reads and check runs of those that are | Its writes start no workflow run, except a dispatch and a pull request it opens or pushes to, whose `pull_request` runs wait for approval ([GitHub](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#triggering-a-workflow-from-a-workflow)); the lane sweep's digest and the monitoring lane rely on this so their own issues start no lane; it has its own per-repository API quota ([ADR 0085](../../../adr/0085-run-org-lanes-from-ci-workflows-under-one-lanes-app-with-central-grants.md)) |
| Lanes App `melodic-automation-lanes`, minted per job by the broker (`.github/actions/request-lane-token`) | `pr-merge.yml`, `pr-run-activity-write.yml` (which the write jobs of `pr-unblock`, `pr-refine` and `work-resolve-issue` call), `intake-triage.yml`, `work-unblock.yml`, `upstream-apply-changelog.yml`, `maintenance-tidy-code-upkeep.yml`, `maintenance-measure-skill-edit.yml` | Its pushes, labels and auto-merge arms must start the next lane's runs unattended, which a `GITHUB_TOKEN` write does not (its pull request pushes start runs only after approval); one App identity also lets the person tests tell a lane from a person ([lane write identity](../../loop-lane/README.md#lane-write-identity)) |
| Release App `melodic-release` (`PLUGIN_RELEASE_APP_PRIVATE_KEY`, `actions/create-github-app-token`) | `release-publish-plugins.yml`, `release-generate-dependabot-changelog-fragments.yml` | A pull request `GITHUB_TOKEN` opens or updates gets its `pull_request` runs only after approval, and these pull requests need theirs unattended |
| Owner token | none | Only the owner's own sessions use it; the babysit scripts count its calls as the `owner-token` API pool |

## Claude secrets

Each Claude secret (an API key or Claude Code OAuth token) is an organization secret, the one
copy every lane reads.

PR Run Plugin Evals keeps its `eval: run` label without `pull_request_target`: the label runs
`pr-run-plugin-evals-label.yml`, which holds no secret, and its completion starts the eval legs on
`workflow_run` from `main`. That recorder run is the head's copy, so the legs read nothing it
wrote: `check-trusted-trigger` resolves the pull request from the run's head, and
`check-label-sender.sh` reads the draft state and a `labeled` event by the triggering listed human
from the API.
