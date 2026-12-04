# PR pipeline

Vertical-slice pointer hub for CI and factory lanes (`#20855`, `#20856`, `control-hub#39`). The monolithic legacy doc was retired after migrating workflows to composable `melodic-software/ci-workflows` callers.

## Canonical sources

- **Architecture decision:** [ADR 0148](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/adr/0148-adopt-composable-ci-workflows-factory-architecture.md)
- **Factory config:** [`.factory.json`](../../../.factory.json) (runners, languages, stage toggles, routing, CONWIP `10/25`, OTel)
- **Glossary:** [`factory-glossary.md`](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md)
- **Composable `ci-workflows` slice docs (`packages/factory-core/src/`):** [slices root](https://github.com/melodic-software/ci-workflows/tree/main/packages/factory-core/src/slices) (`adapters`, `checks`, `config`, `dossier`, `intake`, `observability`, `pr-pipeline`, `sweep`, `work`) and [`shared/README.md`](https://github.com/melodic-software/ci-workflows/blob/main/packages/factory-core/src/shared/README.md)
- **Local artifacts (until Slice 4i):** [`pr-pipeline.yaml`](../pr-pipeline.yaml), [`pr-pipeline.schema.json`](pr-pipeline.schema.json), [`pr-run-activity.md`](pr-run-activity.md), [`resolve-config`](../../../.github/actions/resolve-config/README.md), [`CHANGELOG.md`](CHANGELOG.md) (via `scripts/new-changelog-fragment.sh pr-pipeline <bump>`)

## Lanes

Factory callers (`factory-*.yml`) run `ci-workflows` facades from `.factory.json`. Surviving config-backed lanes in [`lane-rules.json`](../../../.github/actions/resolve-config/lane-rules.json):

| Lane | Starts on |
|---|---|
| `pr-require-checks` | `pull_request` and `merge_group` checks |
| `pr-run-plugin-evals` | Manual dispatch or eval label |
| `maintenance-measure-skill-edit` | Manual dispatch |
| `maintenance-scan-architecture` | Daily schedule or dispatch |
| `maintenance-tidy-code-upkeep` | Weekly schedule or dispatch |
| `post-merge-test-mutation` | `workflow_run` or dispatch after merge |
| `upstream-apply-changelog` | Schedule or dispatch |

## Claude Code CLI releases

`ci-workflows` resolves `cli-version: latest`; `.github/actions/collect-base-activity/action.yml` (`shell_denied`) tracks blocked commands for remaining legacy activity callers.

## zizmor self-repository ignores

`# zizmor: ignore[self-repository]` marks workspace-checked-out (`./.base/`, `./.lane-trusted/`, `./.lane-seal`) action paths, default-branch-tip jobs, and `./.github/workflows/...` reusable calls.

## Section pointers

Retained anchor targets (pre-Slice-4e narrative lives in git history):

### Stages

`.factory.json` (`stages`); legacy schema enum in [`pr-pipeline.schema.json`](pr-pipeline.schema.json).

### Activities

[`pr-run-activity.md`](pr-run-activity.md) and `ci-workflows` `slices/pr-pipeline`.

### Limits

`.factory.json` and [`pr-pipeline.yaml`](../pr-pipeline.yaml).

### Models

`.factory.json` (`routing.stages`).

### Funding

`.github/lane-funding.json` and `ci-workflows` `slices/config`.

### Trust-root paths

`docs/conventions/pr-pipeline.yaml` (`hold_paths`) and `.github/scripts/pr-merge/merge-holds.mjs`.

### Owner pull requests

`ci-workflows` `slices/pr-pipeline` and [filing-prs-and-issues.md](https://github.com/melodic-software/standards/blob/main/standards/process/filing-prs-and-issues.md).

### Dependabot pull requests

`.github/scripts/pr-require-checks/{install-script-pin,dependency-relock}.mjs` and `ci-workflows` `slices/pr-pipeline`.

### Review-only dependencies

`melodic-software/standards`.

### Merge paths

`.github/workflows/pr-require-checks.yml` (`ci-status`).

### Write identities

OIDC token broker (`azure-iac` and `.github/actions/request-lane-token`).

### Outage posture

`.github/actions/check-kill-switch/README.md` and `.github/actions/log-api-budget`.

### Loop caps

`.factory.json` (`conveyor.conwip`) and `ci-workflows` `slices/intake`.

### Attended work

[loop-lane](../../contracts/loop-lane/README.md).

### Patch rules

`.github/actions/resolve-config/patch-rules.schema.json`.

### Native auto-merge

GitHub merge queue and `.github/workflows/pr-require-checks.yml`.

### Red main

`.github/workflows/post-merge-file-demotion-issues.yml`.

### Review-lane holds

`.github/workflows/factory-pr-pipeline.yml` and `pr-require-checks.yml`.

### Verifier verdict

`ci-workflows` `slices/pr-pipeline`.

### The Merge-Risk line

`.factory.json` (`stages.merge-risk`) and `ci-workflows` `slices/pr-pipeline`.

### The pr-merge lane

Retired into GitHub merge queue plus `ci-status` in `pr-require-checks.yml`.

### The pr-unblock activity workflows

Retired in Slice 4b-1; pin/relock checks remain in `pr-require-checks.yml`.

### The local babysit lane

[`plugins/source-control/skills/babysit-prs`](../../../plugins/source-control/skills/babysit-prs/SKILL.md).

### The monitoring lane

`ci-workflows` `slices/observability`.
