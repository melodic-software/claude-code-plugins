# Adopt composable ci-workflows factory architecture

- Status: accepted
- Date: 2026-12-03
- Supersedes (retired into git history per `docs/adr/AGENTS.md`):
  `ADR 0019` (`0019-share-code-across-plugins-by-vendoring-with-a-sync-gate.md`),
  `ADR 0038` (`0038-restore-the-claude-review-lanes-on-every-push.md`),
  `ADR 0053` (`0053-run-each-pipeline-activity-as-a-model-job-and-a-scripted-report-job.md`),
  `ADR 0066` (`0066-group-pipeline-activities-into-composites-with-effects-and-grants-on-leaves-only.md`),
  `ADR 0067` (`0067-hold-per-activity-never-rules-in-a-trust-root-file.md`),
  `ADR 0082` (`0082-drop-the-c4-rung-and-merge-on-the-verifier-verdict.md`), and
  `ADR 0085` (`0085-run-org-lanes-from-ci-workflows-under-one-lanes-app-with-central-grants.md`)
- Related:
  `melodic-software/control-hub#39`,
  [melodic-software/claude-code-plugins#20856](https://github.com/melodic-software/claude-code-plugins/issues/20856),
  [melodic-software/ci-workflows#1335](https://github.com/melodic-software/ci-workflows/pull/1335),
  [melodic-software/ci-workflows#1336](https://github.com/melodic-software/ci-workflows/pull/1336),
  [melodic-software/ci-workflows#1337](https://github.com/melodic-software/ci-workflows/pull/1337),
  [melodic-software/ci-workflows#1340](https://github.com/melodic-software/ci-workflows/pull/1340),
  [melodic-software/standards#1227](https://github.com/melodic-software/standards/pull/1227),
  [melodic-software/standards#1229](https://github.com/melodic-software/standards/pull/1229)

## Context

Audits across `melodic-software/claude-code-plugins`, `melodic-software/ci-workflows`,
`melodic-software/github-iac`, `melodic-software/azure-iac`, and `melodic-software/standards`
(`control-hub#39`) identified four accepted ADR groups (seven ADR files) in this repository that
locked in latency, workflow proliferation, token waste, and cross-repository coupling:

1. **Vendored copies and post-open sync unblock churn (`ADR 0019`):** Synchronizing shared libraries
   into plugins accumulated 1,234 tracked copies and a post-open `pr-unblock-sync-shared-copies`
   push cycle that invalidated open PR head SHAs and re-triggered review lanes.
2. **Every-push non-cancellable reviews including docs-only security review (`ADR 0038`):** Calling
   `pr-review-hosted` and `pr-review-security-hosted` with `cancel-in-progress: false` and empty
   `docs-only-paths` queued stale head reviews behind newer pushes and ran security LLM sessions on
   verified documentation-only changes.
3. **Per-activity micro-jobs and repo-coupled central grants (`ADR 0053`, `ADR 0066`, `ADR 0067`,
   `ADR 0085`):** Running every leaf activity as its own Actions model job plus scripted report job,
   with trust-root policy JSON files pinned in `claude-code-plugins` `main`, inflated issue
   resolution to 25-43 jobs and coupled the organization token broker and `ci-workflows` callers to
   this plugin marketplace repository.
4. **Polling and first-push failure awaiting `pr-verify` (`ADR 0082`):** Requiring a downstream
   `pr-verify` verdict inside `ci-status` (which triggers `pr-verify` on completion) caused
   guaranteed first-push `CI Status` failures and long polling loops.

Ahead of activating pull-based CONWIP auto-replenishment, the owner approved moving to a composable
`ci-workflows` factory platform (`control-hub#39`, Master Plan v3, December 2-3, 2026) and
implemented the platform foundation across `ci-workflows#1335`, `#1336`, `#1337`, `#1340`, and
`standards#1227`, `#1229`.

## Decision

1. **Composable `ci-workflows` `factory-*.yml` facades and `@factory/core` (`ci-workflows#1335`,
   `#1336`, `#1337`):**
   - Public factory entrypoints live in `melodic-software/ci-workflows` as six composable facades:
     `factory-checks.yml`, `factory-intake.yml`, `factory-dossier.yml`, `factory-work.yml`,
     `factory-pr-pipeline.yml`, and `factory-sweep.yml`, backed by private nested `_agent-leg.yml`
     and vertical-sliced `packages/factory-core/`.
   - `_agent-leg.yml` preserves the two-job untrusted-read vs. trusted-write privilege boundary
     without splitting every leaf activity into separate top-level Actions model+report pairs.
     `@factory/core/config-resolver` resolves 3-tier `.factory.json` settings locally without
     reading policy or trust-root JSON files from `claude-code-plugins` `main`.
   - `ci-workflows` and `github-iac` (via `repo_property_lanes_broker`) own the factory runtime,
     workflow contracts, and broker grants, decoupling the platform from `claude-code-plugins`.
   - Shared factory runtime code lives in `@factory/core` rather than vendored copies across plugins.
     Under the target `ci-workflows` architecture, remaining plugin-local `scripts/shared-copies.txt`
     syncs run pre-push inside `factory-work`, never as post-open PR commits; this repository's
     legacy `pr-unblock-sync-shared-copies` lane remains active in `docs/conventions/pr-pipeline/README.md`
     until Wave 2.3 deletes the retired workflows. This supersedes `ADR 0019`, `ADR 0053`,
     `ADR 0066`, `ADR 0067`, and `ADR 0085`.

2. **Parallel, cancellable PR pipeline and run-proven `spec-verify` (`ci-workflows#1336`,
   `standards#1227`, `#1229`):**
   - `factory-pr-pipeline.yml` executes `code-review`, `security-review` (skipping verified
     docs-only diffs), deterministic `merge-risk`, tiered run-proven `spec-verify` (high-risk
     findings require run-proven command output), and 3-way `bugbot-triage` (`fix`, `dismiss`,
     `ask` with a guard blocking auto-dismissal of security, privacy, auth, migration, and
     concurrency findings) in parallel.
   - Superseded PR heads cancel in-progress read/review runs (`cancel-in-progress: true`), write
     mutations serialize under `pr-pipeline-write-<pr>`, and event-driven check/status completion
     replaces `ci-status` polling loops and guaranteed first-push failures. This supersedes
     `ADR 0038` and `ADR 0082`.

3. **Two-tier `/simplify` placement (`ci-workflows#1336`):**
   - **Tier 1 (pre-push):** `tidy-diff` runs inside `factory-work` before push with zero `HEAD_SHA`
     invalidation.
   - **Tier 2 (post-merge batch):** `factory-sweep.yml` runs periodic batch simplification every
     10-20 merges (default 15) to eliminate cross-PR duplication across files.
   - Post-open `pr-refine` (`fix-docs`) commits that invalidate open PR heads are marked for
     retirement once repository workflows migrate to `ci-workflows`; `pr-refine` remains active
     in `docs/conventions/pr-pipeline/README.md` until its Wave 2.3 workflow deletion PR merges.

4. **Pull-based CONWIP replenishment and parallel-read/atomic-push dossier (`ci-workflows#1337`):**
   - `factory-sweep.yml` and `@factory/core` `wip-slots` schedule pull-based CONWIP replenishment
     (`L=10` / `H=25`; human-authored issues, `main`-red bugs, and changelogs exempt), findings-buffer
     root-cause aggregation, and `.out-of-scope/` + `SCOPE.md` declined-work memory.
   - `factory-dossier.yml` runs independent read-only exploration and research phases in parallel
     into disjoint files (`dossier/explore.md`, `dossier/research.md`), serializes only the short
     rebase-push write step (`dossier-issue-<N>` with up to 3 attempts), and supports
     `verify-existing-fix` when an open PR or merged commit already exists.

5. **Correlated OTel telemetry, `$0` KPI rollups, and Shared Factory Glossary (`ci-workflows#1340`,
   `standards#1227`):**
   - `_agent-leg.yml` and all six `factory-*.yml` facades propagate W3C `traceparent`, emit
     redacted OTLP spans when `OTEL_EXPORTER_OTLP_ENDPOINT` is configured, record `$0` NDJSON KPI
     rollups, and expose read-only status through `packages/factory-monitor` (`status`,
     `bottlenecks`, `trace`, `worktree-audit`, `web-ui`).
   - Cross-repository factory vocabulary is owned centrally in
     [`standards/process/factory-glossary.md`](https://github.com/melodic-software/standards/blob/main/standards/process/factory-glossary.md)
     and loaded on demand via explicit lookup pointers in pipeline and loop-lane docs.

## Alternatives considered

- **Keep amending `ADR 0019`, `ADR 0038`, `ADR 0053`/`0066`/`0067`, `ADR 0082`, and `ADR 0085` in
  place while migrating to `ci-workflows`:** Rejected because leaving those four ADR groups (seven
  ADR files) in `accepted` state directs autonomous agents and CONWIP replenishment to preserve
  per-activity job sprawl, repo-coupled central grants, non-cancellable reviews, and post-open
  sync/refine churn.
- **Retain the seven superseded ADR files in `docs/adr/` with `superseded` status lines:**
  Rejected: `docs/adr/AGENTS.md` requires retired records to live in git history with gaps in
  the numbering marking them, so the seven superseded records (`0019`, `0038`, `0053`, `0066`,
  `0067`, `0082`, `0085`) are removed from `docs/adr/` in this change while remaining recoverable
  from git history.
- **Keep a single serialized lock across all dossier phases and run 5 speculative provider
  adapters:** Rejected per Master Plan v3 (`control-hub#39`): independent read phases (`explore`,
  `research`) write disjoint files and serialize only the atomic push, and `AgentAdapter` ships
  strictly `claude` + `custom-command`.

## Consequences

- `ADR 0019`, `ADR 0038`, `ADR 0053`, `ADR 0066`, `ADR 0067`, `ADR 0082`, and `ADR 0085` are
  superseded and retired from `docs/adr/` into git history per `docs/adr/AGENTS.md`.
- Consumer repositories adopt the composable `factory-*.yml` facades incrementally via `.factory.json`
  and `repo_property_lanes_broker` while legacy `claude-code-plugins` workflows are retired.
- Cross-repository factory terms resolve via explicit on-demand lookup against
  `standards/process/factory-glossary.md` rather than duplicating definitions across repositories.
