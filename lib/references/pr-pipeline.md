# PR pipeline

Vertical-slice pointer hub for CI and automation lanes (`#20855`, `#20856`, `control-hub#39`).

## Canonical sources

- **ADR:** [ci-workflows ADR 0003](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0003-run-shared-automation-from-this-repository-as-capability-workflows.md)
- **Config:** [`automation.json`](../../automation.json) (runners, stages, routing, CONWIP `10/25`, OTel)
- **Glossary:** [`automation-glossary.md`](https://github.com/melodic-software/standards/blob/main/standards/process/automation-glossary.md)
- **`ci-workflows` modules:** [`capabilities`](https://github.com/melodic-software/ci-workflows/tree/main/packages/automation-core/src/capabilities) and [`shared`](https://github.com/melodic-software/ci-workflows/tree/main/packages/automation-core/src/shared) ([capability map](https://github.com/melodic-software/ci-workflows/blob/main/docs/automation-capability-map.md))
- **Local (until Slice 4i):** [`pr-pipeline.yaml`](../../docs/conventions/pr-pipeline.yaml), [`pr-pipeline.schema.json`](../../docs/conventions/pr-pipeline/pr-pipeline.schema.json)

## Lanes

Automation callers (`on-*.yml`) invoke reusable workflows in `melodic-software/ci-workflows` configured by `automation.json`. Surviving local config-backed lanes (`.github/automation-lanes.json`):

| Lane | Starts on |
|---|---|
| `pr-require-checks` | PR/MQ |
| `pr-run-plugin-evals` | Dispatch |
| `upstream-apply-changelog` | Schedule |
| `on-claude-code-release` | Schedule |

## Claude Code CLI releases

`ci-workflows` resolves `cli-version: latest`.

## zizmor self-repository ignores

`# zizmor: ignore[self-repository]` marks workspace-checked-out (`./.base/`, `./.lane-trusted/`, `./.lane-seal`) action paths where `$/` (the running commit `github.sha`) cannot provably load the same commit under every trigger, plus local reusable calls. Every inline ignore points here with `see lib/references/pr-pipeline.md#zizmor-self-repository-ignores`.

A `./.base/` call moves to `$/` (dropping the inline ignore) only when every trigger that can run its job provably checks out `github.sha` into `.base`. Where `.base` holds the live `main` tip resolved at runtime (`resolve-branch-tip`), `./.base/` stays kept because `main` can advance or a dispatch can run off a different ref.

| File | Triggers or callers | `./.base/` calls | Disposition | Deciding trigger and commit check |
| --- | --- | ---: | --- | --- |
| `.github/workflows/file-demotion-issues.yml` | `workflow_run`, `workflow_dispatch` | 9 | convert | Both triggers execute from trusted `main` (`workflow_run` runs on default branch; `workflow_dispatch` gates on `refs/heads/main`), so `$/` loads trusted `main` without inline zizmor ignores. |
| `.github/workflows/intake-label-outside-actor-activity.yml` | `issues`, `issue_comment`, `pull_request_review`, `pull_request_review_comment`, `pull_request_target` | 1 | keep | All five triggers check out `resolve-branch-tip` (`main` tip), which can differ from `github.sha`. |
| `.github/workflows/on-pull-request-merge.yml` | `workflow_run`, `pull_request_target`, `workflow_dispatch` | 1 | convert | Switched API budget reporting to `melodic-software/ci-workflows/.github/actions/report-api-budget@main`, removing the `./.base/` action call. |
| `.github/workflows/on-pull-request-unblock.yml` | `workflow_run`, `workflow_dispatch` | 1 | keep | Both triggers check out `resolve-branch-tip` (`main` tip), which can differ from `github.sha`. |
| `.github/actions/setup-maintenance-write/action.yml` | `file-demotion-issues.yml`, `upstream-apply-changelog.yml` | 2 | convert | Both callers already invoke `setup-maintenance-write` via `$/` on trusted `main`, so inner `check-kill-switch` and `request-lane-token` calls use `$/` without inline zizmor ignores. |
| `.github/workflows/maintenance-delete-stale-branches.yml` | `schedule`, `workflow_dispatch` | 4 | convert | Both jobs gate on `refs/heads/main` and check out `github.sha` into `.base`; both triggers match `$/`. |
| `.github/workflows/maintenance-file-recurring-issues.yml` | `schedule`, `workflow_dispatch` | 2 | convert | Checks out `github.sha` into `.base`; both triggers load the running commit `$/` loads. |
| `.github/workflows/on-pull-request-review.yml` | `pull_request`, `pull_request_target`, `workflow_dispatch` | 1 | convert (deferred) | Only `check-dispatch-head` calls the action; it gates on `workflow_dispatch` on `refs/heads/main` (never runs on PR triggers) and checks out `github.sha`. Kept on `./.base/` until `CI Status` accepts trusted `main` `workflow_dispatch` verdicts on PRs that modify this workflow. |
| `.github/workflows/pr-run-plugin-evals.yml` | `workflow_dispatch` | 5 | convert | Single trigger; `compare-prepare` gates on `workflow_dispatch` on the default branch and exports `base-sha: github.sha`, reused by `compare-record`. |
| `.github/workflows/pr-run-plugin-evals-leg.yml` | `workflow_call` (`pr-run-plugin-evals.yml`, `_measure-skill-edit-pass.yml`) | 4 | convert | Every caller runs on `workflow_dispatch`, invokes this workflow via `$/`, and passes `base-sha: github.sha`. |
| `.github/workflows/upstream-apply-changelog.yml` | `schedule`, `workflow_dispatch` | 33 | convert | Both triggers gate `select-release` on `refs/heads/main` and export `base-sha: github.sha`, which all downstream jobs check out into `.base` (the 6 `./.lane-trusted/` calls remain kept). |

**Composite-action config ignores (`zizmor 1.33.1`):** [zizmor's configuration docs](https://docs.zizmor.sh/configuration/#rules-id-ignore) state that composite action findings cannot be ignored via `zizmor.yml` and must be ignored inline. A direct probe with `zizmor 1.33.1` (`--offline --persona=regular`) on a composite `action.yml` calling `./.github/actions/other` shows the opposite: an empty config reports 1 low `self-repository` finding (exit 12), while `rules.self-repository.ignore: [action.yml]` reports 0 findings with 1 ignored (exit 0). Because `rules.<id>.ignore` matches on base filename (`action.yml` would suppress every composite action in the repository) and the docs call the behavior unsupported (so it may change without notice), this repository keeps **inline ignores only** (no zizmor config file and no filename-wide ignore).

## Section pointers

Retained anchors (pre-Slice-4e narrative lives in git history):

### Stages

[`automation.json`](../../automation.json) (`stages`); [`pr-pipeline.schema.json`](../../docs/conventions/pr-pipeline/pr-pipeline.schema.json).

### Activities

`ci-workflows` `capabilities`.

### Limits

[`automation.json`](../../automation.json); [`pr-pipeline.yaml`](../../docs/conventions/pr-pipeline.yaml).

### Models

`ci-workflows` `shared/configuration` (stage defaults), [`automation.json`](../../automation.json) (`execution.stages`, exceptions) and `standards/components/model-routing/` for `on-*.yml` callers; `.github/automation-lanes.json` (`modelRoutes`) for local lanes above that call `lane-config.mjs model-route` (all but `pr-require-checks` and `pr-run-plugin-evals`).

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

OIDC broker (`azure-iac`; `.github/actions/request-lane-token`).

### Outage posture

`.github/actions/check-kill-switch/README.md`; `.github/actions/log-api-budget`.

### Loop caps

[`automation.json`](../../automation.json) (`workAdmission`); `ci-workflows` `admit-work-items.yml`.

### Attended work

[loop-lane](../../docs/contracts/loop-lane/README.md).

### Patch rules

Retired with `resolve-config`; active grant checks live in [`automation.json`](../../automation.json).

### Native auto-merge

GitHub merge queue; `.github/workflows/on-pull-request-merge.yml` (`stages.merge`).

### Red main

- **Shared default-branch `push` recovery:** `.github/workflows/on-red-main-recovery.yml`, which the `standards` sync delivers from `components/red-main-recovery/on-red-main-recovery-canary.yml`. It takes effect once that file is on `main`, and invokes `melodic-software/ci-workflows/.github/workflows/recover-red-main.yml@main` with the broker grants in `automation.json` (`capabilities.recover-red-main`) for `PR Require Checks` `push` runs on `main` (and `workflow_dispatch`): culprit attribution, demotion clearance, `post-merge: reverted` labeling, and signed auto-revert pull requests.
- **Active repo-specific plugin demotion boundary:** `.github/workflows/file-demotion-issues.yml` and `.github/scripts/post-merge-demotion-alert/` remain the active red-`main` workflow and stay repo-local while live `babysit-prs` contract suites (`scripts/post-merge-demotion-alert.test.sh`, `.github/scripts/post-merge-demotion-alert/workflow.test.mjs`, `resolve-automation-grant.test.mjs`, and `plugins/source-control/skills/babysit-prs/scripts/tests/`) depend on them. They cover `Post Merge Detect Silent Revert` (`push`), scheduled/dispatched `PR Require Checks` (non-`push`, so no trigger overlap with `on-red-main-recovery.yml`), `babysit_postmerge.py` suite quarantine judging, `lift-content v1` blocks, `merge-path` PR labeling, and 4-hour `close-cleared` reconciliation.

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

Edit [`automation.json`](../../automation.json); [`pr-pipeline.yaml`](../../docs/conventions/pr-pipeline.yaml) retires in Slice 4i.

### Concurrency

Per-PR and per-issue groups in `.github/workflows/on-*.yml`.

### The lane sweep

Replaced by `.github/workflows/on-work-admission.yml`, `.github/workflows/on-telemetry-schedule.yml`, `.github/workflows/on-simplify-code.yml`, and `.github/workflows/on-tidy-code.yml`.

### Adoption

Tracked in `control-hub#39`.

## Named readers

- `docs/plugin-philosophy.md`, `docs/conventions/source-control.md`, `lib/references/lifecycle-map.md`
- `docs/contracts/{config-cascade,enforcement-ladder,execution-target}/README.md` and `docs/contracts/loop-lane/*`
- `.github/lane-funding.schema.json`, `.github/scripts/post-merge-demotion-alert/report.mjs`, `.github/scripts/pr-merge/merge-holds.test.mjs`
- `plugins/autonomy/reference/guardrails/work-classes.md`, `plugins/source-control/skills/pull-request/reference/{create,create-body-and-gate,merge}.md`, `plugins/work-items/skills/triage/context/sweep.md`

### Classifier gaps

`ci-workflows` `capabilities/pull-request-review` and `shared/agent-execution`.

### Outside this repository

[`agent-safety.md`](https://github.com/melodic-software/standards/blob/main/standards/process/agent-safety.md).

### Registry provenance

`.github/scripts/lib/`; `ci-workflows` `shared/configuration`.

### Merge authority

GitHub merge queue, `ci-status`, and `on-pull-request-merge.yml` / `merge-pull-request.yml` (`stages.merge`).
