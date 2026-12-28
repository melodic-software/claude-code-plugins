# Design defaults: inputs before a recommendation

Read by `/planning:design` "Design defaults" before a bundled principle shapes a recommendation.
Every default is a recommendation the user can decline. Each rule names the stumble it answers.

## Quality bar

Read the `Quality bar:` line under the Brief's `### Captured assumptions` (`prototype`, `internal`
or `production`). With no such line, use `production` and say so in the round. The bar sets the
depth of the rules below and of "Lifecycle and reversibility". Stumble: the interview records the
bar, and nothing in design read it, so a prototype got production-depth design.

## Consumer standards first

Resolve the consumer's standards through the "Resolution ladder" section of
[`<plugin-root>/reference/standards-contract.md`](../../../reference/standards-contract.md). At
`prototype`, use ambient content only; at `internal` and `production`, read only the files whose
`Applies when` matches the task's surfaces or its design and architecture concerns. A consumer
standard that contradicts a bundled default wins: apply it and record, in the thread it shapes,
`Overrides bundled default <principle> per <standards file>`. An override the Brief already records
is settled. Stumble: `/planning:plan` grounds in the consumer's standards and design read none.

## Quality requirements (NFRs)

A quality requirement the Brief records is settled: a `Quality requirement:` line under
`### Constraints` (one recorded in words with no target counts), or a `target assumed` line under
`### Captured assumptions`. Design to it, cite it, and never ask it again. That covers a question
that narrows it as well, such as what a latency target measures or what extra detail a logging
rule allows: where its wording leaves a gap, design to the plainest reading and state that reading
with its `Basis:` line, so the user can object, rather than asking. A prototype Brief's
`Quality requirements deferred (prototype)` line stands: ask none.

With no Brief, or a Brief at `internal` or `production` that records none, prompt from
[`<plugin-root>/skills/interview/context/nfr-prompts.md`](../../interview/context/nfr-prompts.md): at `internal`, only the prompts
this design touches; at `production`, every prompt, asked or stated as not applying. Record each answer in
`design-threads.md` in that file's `Quality requirement:` line format; "no target needed" counts as
captured. Stumble: the Brief had no slot for quality requirements, and once it gained one, a design
round that re-asks a captured answer spends the user's turn on a settled question.

## Generalize now or wait

The reuse line in
[`<plugin-root>/reference/design-principles.md`](../../../reference/design-principles.md) settles where
reusable logic goes: its shared home, from the first use. The Brief's `Variation intent:` line settles
which options and variation points to build, and is never re-asked: `known` or `category` isolates what
varies up front; `speculative` builds no option for it and keeps the contract free of the first user's
details; `not applicable (confirmed)` raises no question. With no `Variation intent:` line, ask it once,
recommending from the existing structure, upstream context and the reuse default.

Unattended (declared by the caller, never sniffed), follow the interview's rule:

- Only the user's own words settle it: text the user wrote, or a Brief or PRD the user confirmed.
  Text a bot or a teammate wrote informs the recommendation and never settles it; sources that
  conflict count as unstated.
- Unstated, or a `Variation intent:` line that reads `blocked`: record the thread `blocked`, a deferred
  thread tagged **arbiter: USER-RESERVED**, design on the specific shape (it holds either way, since
  generalizing later is a code-only refactor when the variation stays contained), and escalate it
  once, as one blocker line in the run's output.

Stumble: `variation-points.md` and this question read a variation-intent answer no interview asked for.

## Principles thread

Write a `Principles` thread in `design-threads.md`: the principles and `Overrides bundled default`
lines that shaped the design, and how generalize-now-or-wait was settled, citing the Brief's
`Variation intent:` line counts; the user's answer settles it, never this skill. At `prototype`, record
`Principles: deferred (prototype) [RESEARCH: name the principles if it heads for production]`.
Stumble: no step recorded which principles shaped the design or how generalize-now-or-wait was
settled.

## Per-tenant configurability (vendor guidance)

When the Tenancy posture thread finds a multi-tenant product and configurability varies by
tenant, recommend:

- one shared mechanism and one codebase for every tenant: a tenant's one-off need becomes a
  configuration option any tenant could use, never a tenant-specific build, branch or deployment;
- feature flags for temporary variation only (a progressive rollout, an opt-in preview), retired
  once the rollout ends;
- entitlements, not flags, for per-tier access;
- an owner and a removal path for every option.

This is vendor guidance, not a standard: a consumer standard on tenancy or configuration wins.
Stumble: no planning step owned per-tenant variation.

- **Pointer**: when a design sets per-tenant variation, fetch the AWS Well-Architected SaaS Lens
  [General design principles](https://docs.aws.amazon.com/wellarchitected/latest/saas-lens/general-design-principles.html)
  live, the entries on one-off requirements and multiple tenant experiences.

- **Pointer**: when a design separates flags from entitlements, fetch the Azure Architecture
  Center
  [multitenant deployment and configuration: antipatterns to avoid](https://learn.microsoft.com/en-us/azure/architecture/guide/multitenant/approaches/deployment-configuration#antipatterns-to-avoid)
  live, with its
  [feature flags](https://learn.microsoft.com/en-us/azure/architecture/guide/multitenant/approaches/deployment-configuration#feature-flags)
  section.

- **Pointer**: when a design sets a flag's owner or removal, fetch Microsoft's
  [Progressive experimentation with feature flags: considerations](https://learn.microsoft.com/en-us/devops/operate/progressive-experimentation-feature-flags#considerations-for-feature-flags)
  live.
