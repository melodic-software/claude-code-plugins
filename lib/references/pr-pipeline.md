# PR pipeline

Vertical-slice pointer hub for CI and automation lanes (`#20855`, `#20856`).

## Canonical sources

- **ADR:** [ci-workflows ADR 0003](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0003-run-shared-automation-from-this-repository-as-capability-workflows.md)
- **Config:** [`automation.json`](../../automation.json) (runners, stages, routing, CONWIP `10/25`, OTel)
- **Glossary:** [`automation-glossary.md`](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md)
- **`ci-workflows` modules:** [`capabilities`](https://github.com/melodic-software/ci-workflows/tree/main/packages/automation-core/src/capabilities) and [`shared`](https://github.com/melodic-software/ci-workflows/tree/main/packages/automation-core/src/shared) ([capability list](https://github.com/melodic-software/ci-workflows/blob/main/packages/automation-core/src/shared/kernel/capabilities.ts))
- **Local (until Slice 4i):** [`pr-pipeline.yaml`](../../config/pr-pipeline.yaml), [`pr-pipeline.schema.json`](../../schemas/pr-pipeline/pr-pipeline.schema.json)

## Lanes

Automation callers (`on-*.yml`) invoke reusable workflows in `melodic-software/ci-workflows` configured by `automation.json`. Surviving local config-backed lanes (`.github/automation-lanes.json`):

| Lane | Starts on |
|---|---|
| `pr-run-plugin-evals` | Dispatch |
| `upstream-apply-changelog` | Schedule |
| `on-claude-code-release` | Schedule |

## Claude Code CLI releases

`ci-workflows` resolves `cli-version: latest`.

## zizmor self-repository ignores

Call this repository's own actions with `$/`, which loads the running commit (`github.sha`).

Use a checked-out path (`./.base/`, `./.lane-trusted/`) only where `$/` cannot provably load the same commit under every trigger that can run the job. For example, a `.base` that holds the live `main` tip can differ from `github.sha`, because `main` can advance or a dispatch can run off a different ref. Such a call needs an inline `# zizmor: ignore[self-repository]`. Every inline ignore points here with `see lib/references/pr-pipeline.md#zizmor-self-repository-ignores`.

**Composite-action config ignores (`zizmor 1.33.1`):** [zizmor's configuration docs](https://docs.zizmor.sh/configuration/#rules-id-ignore) state that composite action findings cannot be ignored via `zizmor.yml` and must be ignored inline. A direct probe with `zizmor 1.33.1` (`--offline --persona=regular`) on a composite `action.yml` calling `./.github/actions/other` shows the opposite: an empty config reports 1 low `self-repository` finding (exit 12), while `rules.self-repository.ignore: [action.yml]` reports 0 findings with 1 ignored (exit 0). Because `rules.<id>.ignore` matches on base filename (`action.yml` would suppress every composite action in the repository) and the docs call the behavior unsupported (so it may change without notice), this repository keeps `self-repository` ignores **inline only** (`.github/zizmor.yaml` holds no `self-repository` entry).

## Section pointers

Retained anchors (pre-Slice-4e narrative lives in git history):

### Stages

[`automation.json`](../../automation.json) (`stages`); [`pr-pipeline.schema.json`](../../schemas/pr-pipeline/pr-pipeline.schema.json).

### Activities

`ci-workflows` `capabilities`.

### Limits

[`automation.json`](../../automation.json); [`pr-pipeline.yaml`](../../config/pr-pipeline.yaml).

### Models

`ci-workflows` `shared/configuration` (stage defaults), [`automation.json`](../../automation.json) (`execution.stages`, exceptions) and [`levels.json`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/run-automation-core/levels.json) (level to model) for `on-*.yml` callers; `.github/automation-lanes.json` (`modelRoutes`) for local lanes above that call `lane-config.mjs model-route` (all but `pr-run-plugin-evals`).

### Funding

`.github/lane-funding.json`; `ci-workflows` `shared/configuration`.

A role's API key comes only from a Claude Console organization linked to a plan the owner holds, so
it spends that plan's
[included credits](https://support.claude.com/en/articles/17154008-monthly-api-credits-for-max-and-team-plans),
which expire each billing cycle. The credits cover `claude -p` run with that organization's key, but
not runs of the Claude Code GitHub Action, so an Action lane never gets a key. That organization must
hold no purchased credits, keep auto-reload off and not be invoiced; otherwise requests keep running
on that money after the included credits are spent. There is no paid backstop, because it would only
delay the stop.

### Trust-root paths

`pr-pipeline.yaml` (`merge.diff-check.floor-paths`); `.github/scripts/pr-merge/merge-holds.mjs`.

### Owner pull requests

`ci-workflows` `slices/pr-pipeline`; [filing-prs-and-issues.md](https://github.com/melodic-software/standards/blob/main/standards/process/filing-prs-and-issues.md).

### Dependabot pull requests

`.github/scripts/pr-require-checks/dependency-relock.mjs`.

### Review-only dependencies

`melodic-software/standards`.

### Merge paths

`.github/workflows/pr-require-checks.yml` (`ci-status`).

### Write identities

OIDC broker (`azure-iac`; `ci-workflows` `.github/actions/request-lane-token`).

### Outage posture

`.github/actions/check-kill-switch/README.md`; `.github/actions/log-api-budget`.

### Loop caps

[`automation.json`](../../automation.json) (`workAdmission`); `ci-workflows` `admit-work-items.yml`.

### Patch rules

Retired with `resolve-config`; active grant checks live in [`automation.json`](../../automation.json).

### Native auto-merge

GitHub merge queue; `.github/workflows/on-pull-request-merge.yml` (`stages.merge`).

### Red main

- **Recovery:** `.github/workflows/on-red-main-recovery.yml` calls `recover-red-main.yml` in `melodic-software/ci-workflows`. That is the only automation that names a culprit and opens a revert pull request. It is a managed file from `melodic-software/standards`. It acts on completed scheduled runs of `PR Require Checks` on `main`, and on `workflow_dispatch`. It would also act on `push` runs, but `pr-require-checks.yml` has no `push` trigger.
- **Demotion records:** `.github/workflows/file-demotion-issues.yml` and `.github/scripts/post-merge-demotion-alert/` stay in this repository because `babysit-prs` and `work-items` read their records. They react to the same scheduled runs, to dispatched ones, and to `Post Merge Detect Silent Revert`. They judge quarantined suites, file and close demotion records, file fix issues, and add `post-merge: reverted` to each merged pull request that a push to `main` reverts. They revert nothing.

### Review-lane holds

`.github/workflows/on-pull-request-review.yml`; `pr-require-checks.yml`.

### Verifier verdict

`ci-workflows` `review-pull-request.yml`.

### The Merge-Risk line

[`automation.json`](../../automation.json) (`stages.merge-risk`).

### The pr-merge lane

Retired into GitHub merge queue plus `ci-status`.

### The pr-unblock activity workflows

Retired in Slice 4b-1; pin/relock checks remain in `pr-require-checks.yml`.

### The local babysit lane

[`plugins/source-control/skills/babysit-prs`](../../plugins/source-control/skills/babysit-prs/SKILL.md).

### The monitoring lane

`ci-workflows` `capabilities/telemetry-analysis` and `shared/telemetry`.

### Changing this config

Edit [`automation.json`](../../automation.json); [`pr-pipeline.yaml`](../../config/pr-pipeline.yaml) retires in Slice 4i.

### Concurrency

Per-PR and per-issue groups in `.github/workflows/on-*.yml`.

### The lane sweep

Replaced by `.github/workflows/on-work-admission.yml`, `.github/workflows/on-telemetry-schedule.yml`, `.github/workflows/on-simplify-code.yml`, and `.github/workflows/on-tidy-code.yml`.

### Adoption

Tracked in the cross-repository automation rollout tracker.

### Classifier gaps

`ci-workflows` `capabilities/pull-request-review` and `shared/agent-execution`.

### Outside this repository

[`agent-safety.md`](https://github.com/melodic-software/standards/blob/main/standards/process/agent-safety.md).

### Registry provenance

`.github/scripts/lib/`; `ci-workflows` `shared/configuration`.

### Merge authority

GitHub merge queue, `ci-status`, and `on-pull-request-merge.yml` / `merge-pull-request.yml` (`stages.merge`).

## Named readers

- `docs/plugin-philosophy.md`, `config/source-control.md`, `lib/references/lifecycle-map.md`
- `lib/references/execution-target.md`, `lib/references/enforcement-ladder.md` and `lib/references/loop-lane/*`
- `.github/lane-funding.schema.json`, `.github/scripts/pr-merge/merge-holds.test.mjs`
- `plugins/autonomy/reference/guardrails/work-classes.md`, `plugins/source-control/skills/pull-request/reference/{create,create-body-and-gate,merge}.md`, `plugins/work-items/skills/triage/context/sweep.md`
