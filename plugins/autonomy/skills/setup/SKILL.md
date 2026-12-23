---
description: "Check or configure the repository's autonomy binding under .claude/autonomy/ (org role homes, substrates, budget posture, pipeline slots)."
argument-hint: "<check|apply> [--org-policy-home <locator>|none] [--budget-posture free|paid-opt-in]"
user-invocable: true
disable-model-invocation: true
---

# Setup

## Purpose

Discovery phase of autonomy adoption. Maps the roles in
[`${CLAUDE_PLUGIN_ROOT}/reference/role-topology.md`](${CLAUDE_PLUGIN_ROOT}/reference/role-topology.md) to this org's real instances
and records the result as the schema-versioned binding the resolution ladder in
[`${CLAUDE_PLUGIN_ROOT}/reference/binding-seam.md`](${CLAUDE_PLUGIN_ROOT}/reference/binding-seam.md) reads at the repo-local layer. Never assumes
any org, repo, tracker, or fleet shape. Discovery reads what exists, the interview fills what
it cannot infer, and every landed change is reviewable per
[`${CLAUDE_PLUGIN_ROOT}/reference/wiring-vs-advisor.md`](${CLAUDE_PLUGIN_ROOT}/reference/wiring-vs-advisor.md).

## Actions

- **`check`** (read-only): resolve the effective binding across all rungs of the binding-seam
  resolution ladder. User-global (`~/.claude/autonomy/`) → project (`.claude/autonomy/`) →
  personal override (`.claude/autonomy/**/*.local.*`), additive, plus the org rung when the merged
  layers carry an `org_policy_home` pointer: fetch the org binding via the host CLI with the
  consumer's own auth and fold it in at its ladder position. Report what is bound, what is
  missing, and which layer or rung contributes each value; an unreachable org-policy home is
  warned as not-considered, never silently omitted. Also report whether `node` resolves on PATH
  (`command -v node` through the Bash tool, so the probe works without the hook launcher): every
  hook row runs through `node hooks/exec-bash.mjs`, so without it the hooks do not launch and
  are not enforced. Report each pipeline slot from the record that owns it. No writes.
- **`apply`** (idempotent): run discovery, then write or update the project binding. Re-running
  reads the existing binding and proposes deltas; it never overwrites blind and never touches
  unrelated user content. All project paths anchor at the project root. Resolve
  `${CLAUDE_PROJECT_DIR}` (fall back to the repository toplevel) before writing; invoking the
  skill from a subdirectory must never create a nested `.claude/autonomy/`.

## Argument surface (enumerated)

| Argument | Values | Headless default |
|---|---|---|
| action | `check` \| `apply` | (required) |
| `--org-policy-home` | repository locator, optionally `#<path>` to the binding document \| `none` | `none` |
| `--budget-posture` | `free` \| `paid-opt-in` | `free` |

A locator without `#<path>` triggers document discovery at bind time (the binding instance
document is found by its schema-versioned shape per the org repo's own layout) and the
resolved path is persisted alongside the pointer so later fetches are deterministic.

The guardrail slice below is argument-selected: it runs only when the free-text remainder of the
invocation names it, for example `apply` followed by "wire the guardrail slice"; none of the
enumerated flags selects it.

`apply` with every argument supplied runs non-interactively, no prompts, so automation and
headless use work. With arguments missing, discovery infers first and interviews only the
gaps (convention ladder: config present → use it; absent → infer, persist once the operator confirms; cannot infer →
ask and offer to persist; otherwise → safe free-tier default).

## Discovery (apply)

1. **Role homes**: inspect the repository and, when a host CLI with the consumer's own auth is
   available, the org, which repositories hold the CI-orchestration, settings-as-code, and
   org-policy roles. A solo/no-org adopter terminates at the binding-seam contract's terminal
   default: the repo-local binding is the whole binding, free-tier defaults throughout.
2. **Substrate availability**: what execution surfaces exist (local machine, CI runners,
   self-run infrastructure). Recorded as declared posture, not probed destructively.
3. **Budget posture**: `free` unless the user explicitly opts into `paid-opt-in`; anything
   paid is advisory + explicit opt-in with cost surfaced first (wiring-vs-advisor).
4. **Pipeline slots**: runner, git host, ticket tracker, observability. Each slot reads what steps
   1 and 2 and the work-items tracker binding already found (observability has no record, so this
   step scans for it), lays out the
   option classes with no preference, looks up the price of any option that can bill at run time,
   and hands wiring to the slot's owner. No price is ever written to the binding or this skill.
   Read [`context/pipeline-slots.md`](context/pipeline-slots.md) when `apply` reaches this step or
   `check` reports slots: it owns the slot-to-owner table, the option classes, and the live
   price-research step.

## Written binding

`apply` writes `.claude/autonomy/binding.json` with these serialized keys:

- `schema_version` (string, from `"1.0"`);
- `roles`, an object keyed by the kebab-case role names of the role-topology contract
  (`capability-distribution-home`, `ci-orchestration-home`, `settings-as-code-home`,
  `org-policy-home`, `runner-execution-home`); a value may be null (unborn role, or no org
  instance, never invented);
- `org_policy_home`, the pointer (or `null`), with its resolved document path when
  discovered;
- `budget_posture`. `free` | `paid-opt-in`;
- `substrate`, an object with kebab-case surface keys (`local-machine`, `ci-runners`,
  `self-run-infrastructure`), boolean values.

The same file name is the shape at every layer: the user-global layer is
`~/.claude/autonomy/binding.json`, the project layer `.claude/autonomy/binding.json`, and
each layer's personal override `binding.local.json` beside it. The project file is tracked
(team-shared); recommend the recursive consumer `.gitignore` line: `.claude/**/*.local.*`.
Layers resolve per the binding-seam ladder, additively: user-global → org binding (when
pointed) → project → personal override. The guardrail slice adds its `guardrails` section
additively: a binding without a slice's section is valid
(absent-section tolerance) and no schema major bump is needed for an additive section.

## Guardrail binding resolution

How guardrail policy resolves across the two governance surfaces the guardrail contract
splits policy into. This section owns resolution; the [guardrail slice below](#guardrail-slice)
(detect → bind → live-validate → fail-closed) is the action that produces the security binding
this order resolves.

**Two-surface split.** Security-sensitive guardrail axes. Isolation bindings with their
runtime markers, merge policy, verification blocking knobs, per-class verification
topology, promotion state, escalation
routes, admission rules and caps. Bind only in the security binding document in the
settings-as-code home, outside the blast radius of the agents it governs. Its schema is
contract-owned and ships at
[`schemas/guardrails-security-binding.schema.json`](schemas/guardrails-security-binding.schema.json);
[`scripts/check-security-binding.mjs`](scripts/check-security-binding.mjs) validates a
document (schema shape + the semantic rules the schema cannot express) and, with
`--evidence`, resolves each promotion cell's effective state against a promotion-evidence
source, the bound state is a ceiling contrary evidence lowers without writing the
binding. Read the
[admission-policy leaf](${CLAUDE_PLUGIN_ROOT}/reference/guardrails/admission-policy.md) directly
when binding admission rules and caps: it owns the decision table, the wildcard precedence rule,
and the `override_justification` floor those caps enforce. Non-security axes remap in the
additive `guardrails` section of the repo-local binding: class→label strings (which local label
means which work class; read the
[work-classes leaf](${CLAUDE_PLUGIN_ROOT}/reference/guardrails/work-classes.md) directly when
resolving what a label maps to; it owns the risk-property bundles and promotion discipline behind
each class) and cost-tier→model names. Vocabulary remaps only, never policy content.

**A third home that is not a governance surface.** Two axes of the
[verification-topology leaf](${CLAUDE_PLUGIN_ROOT}/reference/guardrails/verification-topology.md)
bind in this plugin's `userConfig` rather than either governance surface: the verification lens
pool, and whether the advisory visual narration lane runs. Neither counts anything, the pool
contributes to no floor, and the narration lane has no security-binding cell at all, so neither can
weaken a floor, which is what lets them sit on an operator surface. The placement holds only while
no settings file a watched repository commits can set this plugin's options, so a repo cannot dial
its own verification. The slice proposes neither as a binding field.

- **Pointer**: when checking which settings scopes plugin options are read from, fetch
  <https://code.claude.com/docs/en/settings-reference#pluginconfigs> live.

**Layered resolution order.** Org-policy-home defaults → settings-as-code per-repo
security binding → repo-local non-security remaps. Later layers refine earlier ones for
non-security axes only; no repo-local (agent-writable) value ever supplies or overrides a
security axis.

**Security-binding locator registry.** When settings-as-code is a separate repository,
the org-policy home carries the repo→security-binding-document registry the dispatch seam
resolves each repository's security binding through. One registry, resolvable per repo,
on the org governance surface.

**Agent-unwritable bootstrap for security resolution.** The repo-local `org_policy_home`
pointer is tolerable for non-security defaults only, a repo-writable pointer would let
an agent redirect the whole chain to a forged policy repository carrying a forged
registry, binding, and matching runtime markers. For security resolution the seam pins
the org-policy-home identity from an agent-unwritable bootstrap: org-level platform
configuration outside repo blast radius (an org-level setting or variable repo agents
cannot write) or the executor's trusted deployment config. Any security resolution that
would depend on a repo-writable pointer, or an unresolvable locator, fail-closes
autonomous dispatch, naming the compliant path (pin the home in org-level configuration
or the executor's deployment config).

**Fail-closed.** An absent or invalid security binding blocks autonomous dispatch.
Every signal enqueues human-gated. Documented defaults exist only for non-security axes;
no security axis ever resolves from a documented default or a repo-local surface.

## Guardrail slice

Wires the enforced state of the [guardrail contract](${CLAUDE_PLUGIN_ROOT}/reference/guardrails.md)
(open it, then the `guardrails/<leaf>.md` it routes to, for whatever axis is in question): detect,
bind, live-validate, fail-closed, always detect-diff-reconciling against the org's existing
guardrail surfaces. The [resolution section above](#guardrail-binding-resolution) owns how bound
policy resolves; this slice is the action that produces the security binding it resolves. Read
[`context/guardrail-slice.md`](context/guardrail-slice.md) when `apply` reaches the guardrail
slice: it owns the per-layer wiring, the isolation-ladder probe (recipe in
[`templates/isolation-probe.md`](templates/isolation-probe.md)), the security-binding schema and
its validator, and the paid-SKU opt-in surface. It reads
[`context/windows-surfaces.md`](context/windows-surfaces.md) when a surface's host is Windows, and
[`context/container-surfaces.md`](context/container-surfaces.md) on a local surface. The
slice is argument-selected, so a run that does not select it never needs the file.

## Runner note

The [runner design pack](${CLAUDE_PLUGIN_ROOT}/reference/runner.md) is bindable-when-born:
until a build trigger fires and the runner-execution home is born, setup records nothing
runner-specific. No probe, no wiring, no binding section for the unborn home. The runner
pipeline slot is a different thing, the surface agent jobs run on today, and records only into
`substrate`. The single
exception is escalation notification routes, which already home on the security surface: the
severity axis (`notice`/`attention`/`urgent`) and the personal-push tier are prepared as route
options through the security binding's `escalation_severity`, `escalation_severity_routes`, and
`escalation_ack` keys, a reviewable change on the settings-as-code home like every other
security axis, never repo-local. The route set, its two-step severity resolution, and the
per-class default severities are specified by the
[runner escalation leaf](${CLAUDE_PLUGIN_ROOT}/reference/runner/escalation.md); this note points
there rather than restating them. The full lifecycle state model and each transition's telemetry
are specified by the
[runner lifecycle leaf](${CLAUDE_PLUGIN_ROOT}/reference/runner/lifecycle.md); read it directly
when tracing how a leased item moves through its states, since this note does not restate the
state machine. The ownership-seam map assigning each part of the runner to its owning home is
specified by the [runner topology leaf](${CLAUDE_PLUGIN_ROOT}/reference/runner/topology.md); read
it directly when placing a runner obligation on its home, since this note does not re-derive the
split.

## Next

- After `apply`: /autonomy:setup check.
- The binding checks clean: /work-items:work-loop, launched via /loop.

## Gotchas

- **Two bindings.** The repo-local autonomy binding lives under `.claude/autonomy/`. The security
  binding is a separate artifact on the settings-as-code home and carries only the guardrail
  security axes. Never put a repo-local section into the security binding, or a security axis into
  the repo-local one. Both are "schema-versioned", so always say which one a section belongs to.

## What this skill does not do

- Wire telemetry, return capture, trigger adapters, or routines. Their contracts under
  `${CLAUDE_PLUGIN_ROOT}/reference/` are for an adopter to bind by hand.
- Write the plugin cache, Claude Code user settings, or `pluginConfigs`, per the uniform setup
  contract (`docs/plugin-philosophy.md` "Setup is explicit and repeatable" in the marketplace
  repository). Nor platform settings.
- Assume the shape of any particular org or fleet, a run against an unknown repo asks or
  defaults; it never guesses silently.
- Recommend or privilege any observability vendor, or any option in another pipeline slot.
  Classes only; the deployment picks instances.
- State a price from memory or store one anywhere: prices are fetched live and shown, cited, in
  the run's reply only.
