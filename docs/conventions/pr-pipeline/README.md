# PR pipeline convention

Owner contract for GitHub Actions PR pipeline lanes once a pull request is marked ready. Local loop
sessions follow [`loop-lane`](../../contracts/loop-lane/README.md).

## Shared factory glossary

Look up cross-repo factory terms (`Activity`, `Conveyor`, `Reconciler`, `Slot`, `Token broker`,
`Trust root`, `Unblock`, `Upkeep`, `Verifier`) on demand before naming lanes, labels, or sections:
[Shared factory glossary](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md).

## Files

| Path | Holds |
|---|---|
| `README.md` | <a id="files"></a>Hub index and lane registry table; no config values |
| `pr-pipeline.schema.json` | JSON Schema for `docs/conventions/pr-pipeline.yaml` |
| `pr-run-activity.md` | Two-job read/write activity runner contract |
| `examples/` | Worked config examples |
| `CHANGELOG.md` | Release history via `.changes/pr-pipeline/` fragments |

## Vertical slices

| Slice | Index | Legacy anchors |
|---|---|---|
| Stages | [stages/README.md](stages/README.md) | <a id="stages"></a><a id="refine-before-review"></a>[stages](stages/overview-order.md), [refine](stages/refine.md) |
| Lanes | [lanes/README.md](lanes/README.md) | <a id="the-pr-unblock-activity-workflows"></a><a id="the-work-unblock-sweep"></a><a id="outage-posture"></a><a id="owner-pull-requests"></a><a id="the-prototype-lane"></a>[unblock](lanes/pr-unblock-activities.md), [sweep](lanes/work-unblock-sweep-sweep-cadence.md), [outage](lanes/outage-posture.md), [owner PRs](lanes/owner-pull-requests-eligibility.md), [prototype](lanes/prototype.md) |
| Activities | [activities/README.md](activities/README.md) | <a id="activities"></a><a id="patch-rules"></a><a id="slots-and-order"></a><a id="concurrency"></a><a id="outputs-and-skips"></a>[definitions](activities/definitions-fields.md), [patch rules](activities/patch-rules-refusals.md), [slots](activities/slots-and-order.md), [concurrency](activities/concurrency.md), [outputs](activities/outputs-and-skips.md) |
| Merge & verify | [merge/README.md](merge/README.md) | <a id="merge-authority"></a><a id="the-local-babysit-lane"></a><a id="the-pr-merge-lane"></a><a id="native-auto-merge"></a><a id="synced-copies"></a><a id="dependabot-pull-requests"></a><a id="the-merge-risk-line"></a><a id="review-only-dependencies"></a><a id="registry-provenance"></a><a id="classifier-gaps"></a><a id="verifier-verdict"></a><a id="the-pr-verify-commit-status"></a>[authority](merge/authority.md), [babysit](merge/babysit-identity-and-risk.md), [pr-merge](merge/pr-merge-eligibility.md), [auto-merge](merge/auto-merge-arming.md), [merge-risk](merge/merge-risk-line-format.md), [review-only deps](merge/merge-risk-review-only-dependencies.md), [verifier](merge/verifier-verdict-trigger-and-spec.md) |
| Holds & trust | [holds/README.md](holds/README.md) | <a id="review-lane-holds"></a><a id="trust-root-paths"></a>[review-lane holds](holds/review-lane-holds-labels-and-triggers.md), [trust-root paths](holds/trust-root-paths.md) |
| Operations & limits | [operations/README.md](operations/README.md) | <a id="the-lane-sweep"></a><a id="the-monitoring-lane"></a><a id="write-identities"></a><a id="claude-secrets"></a><a id="models"></a><a id="funding"></a><a id="loop-caps"></a><a id="limits"></a><a id="wip-cap"></a><a id="adoption"></a><a id="review-threads"></a><a id="merge-paths"></a><a id="red-main"></a><a id="attended-work"></a><a id="branch-cleanup"></a><a id="planning-lane-work"></a><a id="changing-this-config"></a><a id="zizmor-self-repository-ignores"></a><a id="outside-this-repository"></a><a id="names"></a><a id="not-settled-yet"></a><a id="versioning"></a>[monitoring](operations/monitoring-lane-collection.md), [models](operations/models-routing.md), [limits](operations/limits-table-core.md), [wip cap](operations/wip-cap-thresholds.md), [zizmor](operations/zizmor-ignores.md), [red main](operations/red-main-detection.md) |

## Lanes

| Lane | Starts on |
|---|---|
| `pr-refine` | Ready markdown PRs (`fix-docs`); see [stages/refine.md](stages/refine.md) |
| `pr-review-hosted`, `pr-review-security-hosted` | Ready `pull_request` heads; see [lanes/overview-execution.md](lanes/overview-execution.md) |
| `pr-verify` | Completed passing or hold-only `pr-require-checks` runs; see [merge/verifier-verdict-trigger-and-spec.md](merge/verifier-verdict-trigger-and-spec.md) |
| `pr-require-checks` | Pull request checks and verify verdicts; see [lanes/overview-gates.md](lanes/overview-gates.md) |
| `pr-unblock-resolve-conflicts`, `pr-unblock-address-feedback`, `pr-unblock-review-dependency`, `pr-unblock-fix-ci`, `pr-unblock-sync-shared-copies`, `pr-unblock-fix-test-scope` | Dispatched merge blockers; see [lanes/pr-unblock-activities.md](lanes/pr-unblock-activities.md) |
| `pr-merge` | Green checks or lifted holds; see [merge/pr-merge-eligibility.md](merge/pr-merge-eligibility.md) |
| `work-unblock` | Issue closes and 15-minute sweeps; see [lanes/work-unblock-sweep-sweep-cadence.md](lanes/work-unblock-sweep-sweep-cadence.md) |
| `maintenance-scan-architecture` | Daily schedule or write-actor dispatch; see [lanes/scans-and-gates-architecture-scans.md](lanes/scans-and-gates-architecture-scans.md) |
| `work-prototype-issue` | `needs-prototype` status transitions; see [lanes/prototype.md](lanes/prototype.md) |

## Claude Code CLI releases

See [operations/claude-code-cli-releases.md](operations/claude-code-cli-releases.md).
