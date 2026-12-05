# PR pipeline

Vertical-slice pointer hub for CI and factory lanes (`#20855`, `#20856`, `control-hub#39`).

## Canonical sources

- **ADR:** [ADR 0148](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/adr/0148-adopt-composable-ci-workflows-factory-architecture.md)
- **Config:** [`.factory.json`](../../../.factory.json) (runners, stages, routing, CONWIP `10/25`, OTel)
- **Glossary:** [`factory-glossary.md`](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md)
- **`ci-workflows` slices:** [slices](https://github.com/melodic-software/ci-workflows/tree/main/packages/factory-core/src/slices) and [`shared/README.md`](https://github.com/melodic-software/ci-workflows/blob/main/packages/factory-core/src/shared/README.md)
- **Local (until Slice 4i):** [`pr-pipeline.yaml`](../pr-pipeline.yaml), [`pr-pipeline.schema.json`](pr-pipeline.schema.json), [`pr-run-activity.md`](pr-run-activity.md), [`resolve-config`](../../../.github/actions/resolve-config/README.md), [`CHANGELOG.md`](CHANGELOG.md)

## Lanes

Factory callers (`factory-*.yml`) invoke `ci-workflows` facades from `.factory.json`. Surviving config-backed lanes ([`lane-rules.json`](../../../.github/actions/resolve-config/lane-rules.json)):

| Lane | Starts on |
|---|---|
| `pr-require-checks` | PR/MQ |
| `pr-run-plugin-evals` | Dispatch |
| `maintenance-measure-skill-edit` | Dispatch |
| `maintenance-scan-architecture` | Daily |
| `maintenance-tidy-code-upkeep` | Weekly |
| `post-merge-test-mutation` | Post-merge |
| `upstream-apply-changelog` | Schedule |

## Claude Code CLI releases

`ci-workflows` resolves `cli-version: latest`; `.github/actions/collect-base-activity/action.yml` (`shell_denied`) tracks blocked commands.

## zizmor self-repository ignores

`# zizmor: ignore[self-repository]` marks workspace-checked-out (`./.base/`, `./.lane-trusted/`, `./.lane-seal`) action paths and local reusable calls.

## Section pointers

Retained anchors (pre-Slice-4e narrative lives in git history):

### Stages

`.factory.json` (`stages`); [`pr-pipeline.schema.json`](pr-pipeline.schema.json).

### Activities

[`pr-run-activity.md`](pr-run-activity.md); `ci-workflows` `slices/pr-pipeline`.

### Limits

`.factory.json`; [`pr-pipeline.yaml`](../pr-pipeline.yaml).

### Models

`.factory.json` (`routing.stages`).

### Funding

`.github/lane-funding.json`; `ci-workflows` `slices/config`.

### Trust-root paths

`pr-pipeline.yaml` (`hold_paths`); `.github/scripts/pr-merge/merge-holds.mjs`.

### Owner pull requests

`ci-workflows` `slices/pr-pipeline`; [filing-prs-and-issues.md](https://github.com/melodic-software/standards/blob/main/standards/process/filing-prs-and-issues.md).

### Dependabot pull requests

`.github/scripts/pr-require-checks/{install-script-pin,dependency-relock}.mjs`.

### Review-only dependencies

`melodic-software/standards`.

### Merge paths

`.github/workflows/pr-require-checks.yml` (`ci-status`).

### Write identities

OIDC broker (`azure-iac`; `.github/actions/request-lane-token`).

### Outage posture

`.github/actions/check-kill-switch/README.md`; `.github/actions/log-api-budget`.

### Loop caps

`.factory.json` (`conveyor.conwip`); `ci-workflows` `slices/intake`.

### Attended work

[loop-lane](../../contracts/loop-lane/README.md).

### Patch rules

`.github/actions/resolve-config/patch-rules.schema.json`.

### Native auto-merge

GitHub merge queue; `factory-pr-pipeline.yml` (`stages.merge`).

### Red main

`.github/workflows/post-merge-file-demotion-issues.yml`.

### Review-lane holds

`.github/workflows/factory-pr-pipeline.yml`; `pr-require-checks.yml`.

### Verifier verdict

`ci-workflows` `slices/pr-pipeline`.

### The Merge-Risk line

`.factory.json` (`stages.merge-risk`).

### The pr-merge lane

Retired into GitHub merge queue plus `ci-status`.

### The pr-unblock activity workflows

Retired in Slice 4b-1; pin/relock checks remain in `pr-require-checks.yml`.

### The local babysit lane

[`plugins/source-control/skills/babysit-prs`](../../../plugins/source-control/skills/babysit-prs/SKILL.md).

### The monitoring lane

`ci-workflows` `slices/observability`.

### Changing this config

Edit [`.factory.json`](../../../.factory.json); [`pr-pipeline.yaml`](../pr-pipeline.yaml) retires in Slice 4i.

### Concurrency

Per-PR and per-issue groups in `.github/workflows/factory-*.yml`.

### The lane sweep

Retired in Slice 4b-2; replaced by `.github/workflows/factory-sweep.yml`.

### Adoption

Tracked in `control-hub#39`.

### Classifier gaps

`ci-workflows` `slices/pr-pipeline`.

### Outside this repository

[`agent-safety.md`](https://github.com/melodic-software/standards/blob/main/standards/process/agent-safety.md).

### Registry provenance

`.github/scripts/lib/`; `ci-workflows` `slices/config`.

### Merge authority

GitHub merge queue, `ci-status`, and `factory-pr-pipeline.yml` (`stages.merge`).
