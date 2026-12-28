# Cross-repo reuse and topology synthesis rubric (2+ repositories only)

This context file defines the conditional **Cross-repo reuse & topology** dimension for
`/improvement:find`.

## Activation gate (zero overhead on single-repo runs)

Activate this dimension **strictly when two or more repositories are in scope** (resolved via
`--repo`, `--repos-from`, `--owner`, `--fleet`, or multi-repo wording per
`<plugin-root>/reference/target-scope.md`). On a single-repo run, omit this dimension completely:
run zero cross-repo probes, emit no cross-repo section, and incur zero extra latency.

## Presence-gated delegation (no inline re-implementation)

Gather cross-repo duplication, coupling, and rule-drift inputs only by delegating to enabled owning
skills:

- **Exact copies, diverged copies, and cross-repo coupling:** `/coupling:reduce` (if enabled;
  read-only analysis in Stage 2 or its `scripts/cross-repo-dups.py` output where exposed).
- **Cross-repo CI/workflow/config and instruction-rule duplication:** `/overengineering:audit` (if
  enabled), `/harness-memory:audit` (if enabled), and `/instruction-placement:audit` (if enabled).

When an owning plugin is absent or disabled, record an explicit `gap:` line naming the plugin and
rank only from the evidence that is available; never fabricate cross-repo duplication metrics.

## Configuration resolution

Read optional `shared_owners` and `topology_boundaries` from `<plugin-root>/reference/config.md`
(zero config is valid):

- `shared_owners.standards_sync`: `{repo, manifest_path}`. Distinguish an **absent** role from an
  **explicit opt-out** (`null` or `{}` in a personal or later layer per
  `<plugin-root>/reference/config.md`, or `repo: null`). Apply the fallback to
  `standards_repository` from `docs/conventions/source-control.yaml` (one owner per value) **only
  when `shared_owners.standards_sync` is absent** (or supplies `manifest_path` without `repo` and
  without opting out), **never** when a layer explicitly opted out with `null`, `{}`, or `repo: null`.
  An explicit opt-out leaves `standards_sync` disabled (report-only).
- `shared_owners.shared_ci`: owning repository for shared reusable CI workflows and actions.
- `shared_owners.shared_packages`: owning repository for shared libraries and packages.
- `shared_owners.governance_iac`: owning repository for forge/org governance IaC policies.
- `shared_owners.cross_repo_hub`: owning repository where human-gated multi-owner topology
  proposals are filed (when unset, multi-owner proposals stay report-only).
- `topology_boundaries.do_not_merge`: unioned list of `{repos, reason}` constraints (personal layer
  may add constraints and never weakens team constraints).

## Graduation decision rubric

Classify every confirmed cross-repo duplicate or coupling cluster into exactly one of four outcomes:

| Outcome | When to choose it | Target owner and gating |
|---|---|---|
| **(A) Keep duplicated (explicit note)** | The copies only look alike and follow different rules, their product lifecycles diverge on purpose, or a veto gate blocks consolidation. Two copies of the same logic are never kept for being only two | No move; record an explicit keep-duplicated rationale so future sweeps do not re-flag it |
| **(B) Graduate to `shared_owners.standards_sync`** | Physical-presence repo configs, policy files, linters, or doc templates that must exist in each repo and stay synced from one canonical source | Route to `shared_owners.standards_sync.repo` (falling back to `standards_repository` in `docs/conventions/source-control.yaml` only when `shared_owners.standards_sync` is absent, never when explicitly opted out via `null`, `{}`, or `repo: null`); if absent with no fallback or explicitly opted out, report-only with a `gap:` noting no active sync owner |
| **(C) Graduate to `shared_owners.shared_ci` / `shared_packages` / `governance_iac`** | Executable reusable workflows/actions (`shared_ci`), shared runtime libraries/scripts (`shared_packages`), or forge/branch/ruleset IaC (`governance_iac`) | Route to the matching resolved role owner; if the role is unset, report-only with a `gap:` naming the unconfigured role |
| **(D) Propose repository topology change (new, split, or merge)** | Persistent multi-repo co-change or ownership mismatch that neither sync nor a shared package resolves cleanly | **Always `human_gated: true`**. Evaluate all 7 veto gates and `topology_boundaries.do_not_merge` first; never auto-implement |

## Fail-closed visibility and trust-boundary veto gates

Evaluate **all seven gates** plus `topology_boundaries.do_not_merge` before proposing any repository
merge, split-recombination, or cross-repo code/workflow relocation. Any triggered gate **vetoes**
the merge or relocation and downgrades the candidate to keep-duplicated or a boundary-preserving
alternative:

1. **Public-vs-private visibility mismatch:** never merge a private repository (or private internal
   code/workflows) into a public repository, and never relocate private artifacts onto a public
   surface.
2. **Public repository on shared self-hosted runners:** never route untrusted public-repository
   workflows onto private/shared self-hosted CI runners.
3. **Secrets, IaC, or privilege-elevation boundary widening:** never combine repositories in a way
   that widens access to deployment secrets, cloud/forge credentials, IaC state, or elevated tokens.
4. **Different forge owner or account boundary:** never propose merging or directly coupling
   repositories across distinct forge organizations or personal accounts without an explicit
   cross-owner boundary decision.
5. **Untrusted-content or data repository mixed with executable or privileged code:** never merge
   untrusted data, scraped inputs, or external-contribution content repos into repositories holding
   privileged automation, release pipelines, or executable tooling.
6. **Incompatible license or published contract break:** never merge repositories with incompatible
   licenses or silently break a published package, API, or CLI contract relied on by external
   consumers.
7. **Unknown visibility (fail closed):** when forge visibility metadata (public/private/internal)
   cannot be verified for any repository involved (offline run, missing forge access, or unreadable
   metadata), **fail closed**: record an explicit `gap:` (`visibility-unknown`) naming the
   repository and **veto** every merge or cross-visibility relocation proposal. Never assume two
   repositories share visibility.

In addition, if a proposed merge or combination involves any pair/group listed in
`topology_boundaries.do_not_merge`, veto it immediately and cite the recorded `reason`.

## Routing and gating

- **Single-owner graduations (Outcomes B and C):** file in the resolved owning repository. Set
  `human_gated: true` (and never auto-route to `/improvement:improve`) whenever the graduation
  affects visibility, runner trust boundaries, or a published/breaking contract.
- **Multi-owner topology moves (Outcome D):** **always** set `human_gated: true`. Route the
  proposal to `shared_owners.cross_repo_hub` when configured; when `cross_repo_hub` is unset, keep
  the proposal **report-only** with a `gap:` noting no hub repository is configured.
