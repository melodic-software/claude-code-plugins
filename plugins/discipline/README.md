# discipline

A Claude Code plugin bundling discipline correctors for one cohesive
capability: pulling a working session back onto a standing discipline that
has lost salience. Each skill re-anchors ONE discipline, applies it to the
current conversation, and corrects what drifted, auditing both the work in
flight and the pre-existing state and choices it trusts. (Some correctors
audit the conversation's own output; others audit state and decisions that
predate the session, a config already on disk, a tool already chosen, because existing state is not
evidence of its own correctness.)

Firing a corrector is a re-anchor, not an accusation. Reaching for one as a
gentle reminder, before the work, or just to set posture, is a
first-class use, and the audit may honestly return clean.

## Contents

- [What each skill does](#what-each-skill-does)
  - [do-your-research](#do-your-research)
  - [follow-our-standards](#follow-our-standards)
  - [follow-operating-procedures](#follow-operating-procedures)
  - [point-dont-copy](#point-dont-copy)
  - [reason-dont-recite](#reason-dont-recite)
  - [tighten-your-output](#tighten-your-output)
  - [recheck-against-upstream](#recheck-against-upstream)
  - [pick-for-the-problem](#pick-for-the-problem)
  - [mind-your-maxims](#mind-your-maxims)
  - [script-the-deterministic-work](#script-the-deterministic-work)
  - [use-your-skills](#use-your-skills)
  - [reuse-or-replace](#reuse-or-replace)
  - [scrutinize-dont-coast](#scrutinize-dont-coast)
  - [sweep-all (composed runbook)](#sweep-all-composed-runbook)
  - [wait-what (one-shot communication repair)](#wait-what-one-shot-communication-repair)
  - [hold-my-hand (standing session posture)](#hold-my-hand-standing-session-posture)
  - [be-ambitious (one-shot request raise)](#be-ambitious-one-shot-request-raise)
- [Consumer conventions](#consumer-conventions)
- [Install](#install)
- [Configuration](#configuration)
  - [Options reference](#options-reference)
  - [How to set these](#how-to-set-these)
  - [Upstream documentation](#upstream-documentation)

| Skill | Discipline it re-anchors |
|---|---|
| `/discipline:do-your-research` | Research and no-assumptions before assertion; its fan-out tier verifies a typed full inventory of the session's claims |
| `/discipline:follow-our-standards` | Alignment to the consuming org's engineering conventions |
| `/discipline:follow-operating-procedures` | The operating procedures in the user's and the project's instruction files, reread from disk on each invocation |
| `/discipline:point-dont-copy` | Pointer over copy. Cite the living source, don't duplicate it |
| `/discipline:reason-dont-recite` | Interrogate inherited content. Precedent describes, it doesn't justify |
| `/discipline:tighten-your-output` | Terseness. Fewer words or lines with no loss of meaning or correctness |
| `/discipline:recheck-against-upstream` | Existing state is not self-justifying. Audit config, code, and infra against current official upstream docs; its fan-out tier compares a whole subsystem doc-by-doc |
| `/discipline:pick-for-the-problem` | Selection fitted to the problem, not reached for out of habit, availability, incumbency, or preconception |
| `/discipline:mind-your-maxims` | Cooperative communication. Grice's maxims plus the AI-augmented transparency maxim |
| `/discipline:script-the-deterministic-work` | Script deterministic sub-work. Run it, then reason over the output |
| `/discipline:use-your-skills` | Actually use the skills in context. Scan the listing, invoke the fitting skill, name skills when delegating |
| `/discipline:reuse-or-replace` | Anti-fragmentation. Reuse the established way or openly replace it, never silently stand up a second parallel way |
| `/discipline:scrutinize-dont-coast` | Adversarial self-scrutiny. Stop coasting on your own recent output; re-examine it through a fresh-context pass and remediate with the user |

The shared method (re-anchor, audit the work in flight, correct forward,
report) lives once at plugin scope in
[`context/re-anchor-audit-correct.md`](context/re-anchor-audit-correct.md);
each skill carries only its own delta.

Beyond the correctors, the plugin ships four **declared further species**: skills that are *not* correctors and re-anchor no discipline of their own:

| Skill | Species | What it does |
|---|---|---|
| `/discipline:sweep-all` | Composed runbook | Runs the whole bundle as one pass. Fans out an audit-only subagent per in-scope corrector except `tighten-your-output`, applies the corrections on the main thread in a fixed order, then runs `tighten-your-output` there last; at session start it reports a cheap posture digest instead |
| `/discipline:wait-what` | One-shot communication repair | User-invoked only. Type it when the last message did not land; the model re-pitches it with the missing context, in ASD-STE100 Simplified Technical English, using the project's ubiquitous language. Never model-invoked, never in the batch |
| `/discipline:hold-my-hand` | Standing session posture | Partitions the remaining work into phases and presents only the current one, never the phases after it beyond a one-line count. Each phase names where to be, its numbered steps and exact commands, the expected output, the common failure, who performs each step, and the exact reply that advances. Never in the batch |
| `/discipline:be-ambitious` | One-shot request raise | User-invoked only. Shows one request beside a raised version (the goal behind it, expert methods and an outside check, more than one field), fenced to the scope you accept, and executes nothing until you answer. Typed after work, it deepens and redoes that work, pausing on a goal or scope change or a decision only you can make. Never model-invoked, never in the batch |

## What each skill does

### do-your-research

Re-anchors research and verification discipline: assert nothing without a
source, verify every concrete specific against the live environment or an
authoritative source, frame the problem before the solution, never act on
ambiguity, and treat training-data recall as unverified. Audits recent
turns for unbacked claims and skipped verification, then corrects forward.
Pending recommendations are audited too: each is grounded per the
[recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/recommendation-basis/README.md)
and reported old → new → why, or unchanged with why; a consequential one that
cannot be settled is withheld as an open question.

Its **fan-out tier** takes over when the accumulated claims justify the
subagent cost ("fact-check everything", "verify every claim", or a `tiered` /
`full` argument). It enumerates a **typed full inventory** of the session's
claims: assumptions, asserted facts, concrete specifics, load-bearing
premises, and pending recommendations, as a checklist so coverage is
provable, and has fresh-context subagents verify each against a primary
source, throttled in bounded waves so a claim-heavy session does not trip a
burst overload. It reports one ledger row per inventory item (no silent
drops), each carrying verdict, source, source tier, consensus count, and
recency. Depth is **configurable**: `tiered` by default (fan subagents out
only over load-bearing items, resolve the rest inline) or `full`
(subagent-verify every item), set via the `research_deep_verification`
`userConfig` option and overridable by the invocation argument. Inside a
`sweep-all` batch the skill never takes this tier.

```shell
/discipline:do-your-research        # re-anchor + audit + correct
/discipline:do-your-research tiered # fan-out tier: typed inventory, subagents over load-bearing items
/discipline:do-your-research full   # fan-out tier: subagent-verify every item
```

### follow-our-standards

Re-anchors alignment to the consuming organization's engineering standards.
Resolves the standards source the consuming project declares (a shared
standards repo, a conventions tree) with progressive, relevance-routed
loading, re-asserts the core principles: DRY / single source of truth, low
coupling and high cohesion, change-together-lives-together, SOLID, clean
code. Audits the work against them with doc citations, and respects a
declared managed / locally-owned boundary.

```shell
/discipline:follow-our-standards    # resolve + re-anchor + audit + correct
```

### follow-operating-procedures

Rereads every instruction file Claude Code loads for the session (the user's, the project's, and
the rules already loaded) with the Read tool, on every invocation, then audits the work in flight
against that text and corrects drift. It stores no procedures and no fallback baseline: the
instruction files are the only source, so no copy in this public repository can drift from them.
It names a missing file and continues, stops when it finds none, and reports drift that needs a
pull request, issue or comment as open without acting on it. Each invocation adds the full text of
those files to the session, so it is invoked on demand and never runs in `sweep-all`.

```shell
/discipline:follow-operating-procedures    # reread + audit + correct
```

### point-dont-copy

Re-anchors pointer-over-copy discipline: cite or link the living source
rather than restating the facts it owns (a paraphrase drifts the same as a
verbatim copy), point at public contracts rather than internal names, and
phrase duties open-ended rather than as closed capability lists.
Duplication starts at two copies. Audits the work for copied content,
internal-name coupling, and closed enumerations, then corrects by pointing.

```shell
/discipline:point-dont-copy         # re-anchor + audit + correct
```

### reason-dont-recite

Re-anchors incumbency discipline: inherited content, a repo's docs,
conventions, structure, processes, is evidence of what is, never a
self-justifying argument for what should be. A choice whose only support is
precedent ("that's how it's done here") or "I don't know why" earns a
first-principles re-derivation, not compliance. The distinct axis from
do-your-research: that skill acquires external evidence you lack; this one
questions internal evidence you inherited. A standards disagreement it
surfaces routes upstream via follow-our-standards.

```shell
/discipline:reason-dont-recite      # re-anchor + audit + correct
```

### tighten-your-output

Re-anchors terseness discipline: say markdown in fewer words with no
semantic loss, write code in fewer lines when readability holds. The code
side re-anchors the consuming org's simpler-code convention, which names the failure modes and the
constraints that are never traded for line count: clarity, tests, error handling, conventions, and
observability. Prose terseness usually has no
dedicated standards doc, so the skill flags that gap rather than inventing a
rubric. Audits the work for avoidable verbosity and tightens only where the
reduction is free. It cuts batch prose file by file and compares each result with
its original, and routes batch code work to a simplify capability.

```shell
/discipline:tighten-your-output     # re-anchor + audit + correct
```

### recheck-against-upstream

Re-anchors the discipline that existing state (config, code, docs, infrastructure) is evidence of what is, never proof that it still matches the upstream it depends
on. Fetches the CURRENT official upstream docs for the surface in play,
diffs the repo's state against them, and classifies each divergence: a
**gap** (docs say X, we do Y, no recorded rationale, including deprecation
and version drift), a **deliberate divergence** (rationale recorded in the
repo docs or an ADR, re-checked only for whether it still holds, since
upstream may have obsoleted it), or an **undocumented divergence** (looks
intentional, has no rationale, and needs the human's call, so it routes to
the repo's ADR/docs convention). Reports what was compared versus skipped; unverified
conformance is not "clean". A distinct axis from `reason-dont-recite`
(internal precedent) and `follow-our-standards` (the org's own standards):
this measures against the external vendor's docs.

Its **fan-out tier** covers a whole subsystem, framework, or repo: it
enumerates every upstream-dependent surface and dispatches fresh-context
subagents doc-by-doc, throttled in bounded waves, to compare each against its
current upstream docs, then reports an inline divergence ledger. It offers to
route gap and undocumented findings to a work-items capability when one is
installed (degrading to a prose offer); deliberate, still-valid divergences
stay report-only. It checkpoints the partial ledger to a durable topic-memory
slice mid-run when one exists, for crash safety, the only persistence it
performs. Inside a `sweep-all` batch the skill never takes this tier.

```shell
/discipline:recheck-against-upstream                  # re-anchor + audit + correct
/discipline:recheck-against-upstream fan-out <scope>  # fan out subagents doc-by-doc over a subsystem
```

### pick-for-the-problem

Re-anchors selection discipline for a tool, library, framework, language, or
approach: the choice fits the problem, not the reflex. Names the five
selection sins: **habit** ("I always use X"), **availability** ("X is at
hand"), **incumbency** ("the repo already uses X"), **preconception**
("I came in believing X"), and **popularity** ("everyone uses X"), and replaces them with the discipline: define
the actual problem first, survey the field, and walk the preference ladder
native (covering the requirements and plausible future ones) > official /
authoritative > vetted third-party. Every dependency is a coupling point
priced at adoption time (abandonment, pricing pivot, license change,
security posture, exit cost); building what already exists is a finding.
When the choice depends on the evaluation, it routes to a research capability
(`/discovery:research`, `-deep` for a big surface) rather than a verdict from
memory, degrading to an explicit cited research pass. Fires at choice-time
and over choices already embedded in the work.

```shell
/discipline:pick-for-the-problem    # re-anchor + audit + correct
```

### mind-your-maxims

Re-anchors cooperative-communication discipline. Points at the primary
sources for the maxims rather than restating them: Grice's Cooperative
Principle and the AI-augmented transparency maxim
([arXiv:2403.15115](https://arxiv.org/abs/2403.15115)), and audits recent
responses AND agent-authored artifacts (docs, PR bodies, prompts) on four
axes it owns: **Quantity** both directions (omitted asked-for detail is a
finding, as is padding), **Relation** (answer the question actually asked, no adjacent answers, tangents, or buried ledes), **Manner** (unambiguous
references, ordered structure, clarity), and **Transparency** (disclose
uncertainty and knowledge/capability boundaries). Truthfulness delegates to
`do-your-research`; pure verbosity to `tighten-your-output`. Benevolence is a
deliberate out-of-scope exclusion (platform / safety-layer territory). Valid
as posture-setting anytime and as an audit once output exists.

```shell
/discipline:mind-your-maxims        # re-anchor + audit + correct
```

### script-the-deterministic-work

Re-anchors the discipline of offloading deterministic sub-work to a script:
when a sub-task's answer follows mechanically from its input (counting,
diffing, sorting, transforming, matching, sweeping, arithmetic), write and
run a script, read its real output, and reason only afterward over that
output. The tier boundary re-anchors the consuming org's enforceability-tiers
convention. Deterministic work gets scripted, detect-then-judge gets only
its detect half scripted while the verdict stays judgment, and
reasoning-only is never scripted. The in-task "script it now" application has
no standards doc yet, so the skill flags that gap. The discipline runs in
both directions: analysis reasons over a script's output, and generation
emits a deterministic scaffold (a PR body, an issue, a report, config
boilerplate) from a script or a native template so model output is reserved
for the judgment slots. Distinct from a standing-automation capability:
recurring checks belong in a hook, this corrector owns the one-off,
session-time script.

Its `lever-check` mode answers one question for a change repeated across
several sites: build a lever (a script or tool that makes the change) or edit
each site by hand. `/implementation:implement` asks it before a block that
applies one change at three or more sites, and
`/implementation:implement-dispatch` asks it before fanning one change out to
workers, also asking whether one run of the lever covers every unit. The
`lever_scope` setting decides the answer: `deterministic` (default) builds a
lever only for a mechanical change; `non-trivial` builds one for
judgment-bearing changes too, with an established codemod tool. Either way the
first site is edited by hand and the lever's result on it is compared, then
the lever is run again on its own output and must leave no diff, before the
lever runs on the rest.

```shell
/discipline:script-the-deterministic-work   # re-anchor + audit + correct
/discipline:script-the-deterministic-work lever-check rename retryLimit to maxRetries in 31 deploy files
```

### use-your-skills

Re-anchors skill-use discipline: the skill listing (every skill's name and
description) is in context so the fitting skill gets invoked, not reinvented.
Scans the listing against the conversation and the task, invokes the skill that
already owns a procedure rather than improvising it, and, because a fresh
non-fork subagent does not inherit the parent's listing, names the relevant
skills in a delegation prompt, recommending a custom subagent's `skills:`
preload for a discipline it should always carry. Audits recent work for a skill
that should have fired and did not, and corrects by invoking it now. Description
quality routes to `/skill-quality:check` and listing-budget overflow to
`/harness-config:audit`; this skill audits use, not surfaceability. A per-prompt
`UserPromptSubmit` routing hook is deliberately deferred.

```shell
/discipline:use-your-skills         # re-anchor + audit + correct
```

### reuse-or-replace

Re-anchors anti-fragmentation discipline: when an established way of doing
something already exists, new work reuses it or openly replaces it (migrate the
uses, record the decision). It never silently stands up a second, parallel way
alongside. The sin is the silent second way, not divergence: replacing the
established way is first-class when evidence backs an improvement or its
rationale is missing, incumbency-only, or stale, and blind trust in the status
quo is explicitly bad. Divergence is allowed but owes a recorded rationale
proportional to blast radius, an ADR/docs entry for durable changes, a
PR/commit note for small ones; no recorded reason is the finding. Scope is the
unlintable approach level (idioms, structure, naming shapes, error handling,
doc formats, process); mechanical style belongs to linters. Distinct from
`reason-dont-recite`, the evaluation side, which asks whether the inherited convention is justified,
and carved out from `pick-for-the-problem` (which owns tool and dependency
selection, where matching the incumbent is a selection sin, not a consistency
win).

```shell
/discipline:reuse-or-replace        # re-anchor + audit + correct
```

### scrutinize-dont-coast

Re-anchors a *meta* discipline rather than a single content axis. Don't coast
on your own recent output. Confidence that work is sound is not evidence that
it is. The adversarial re-examination runs in a fresh-context
(non-fork) subagent blind to the reasoning that produced the output. It makes
two deliberate, documented deltas to the shared loop. It **stops the
trajectory first** and **remediates with the user** rather than autonomously.
Negative routing: pre-implementation plan stress-tests go to
`/planning:devils-advocate`, review checkpoints to `/review:quality-gate`, and
single-axis flaws to the sibling that owns them.

```shell
/discipline:scrutinize-dont-coast   # re-anchor + audit + correct
```

### sweep-all (composed runbook)

A **declared further species**, a router that composes the correctors,
carrying no discipline of its own. Two modes: at conversation start it derives
a cheap posture digest from the skill listing and each corrector's tier
metadata (no bodies load, no audit); mid-session it runs the full pass, arming the plugin's `PreToolUse` write guard (`hooks/sweep-all-write-guard.mjs`, enabled by `sweep_all_write_guard_enabled`, default `true`) before fanning out a conversation-inheriting fork subagent per in-scope corrector for
an audit-only walk, verifying the working tree digest and disarming the guard after collection, then applying the corrections once on the main thread in a
fixed order (`use-your-skills` first, `tighten-your-output` last, audited on
the main thread with no fork). The full
pass preflights that its subagents really do inherit the conversation and
degrades to the posture digest when they do not. Auditing blind would write
fabricated corrections to the working tree. Membership
is resolved by reading each corrector's colocated `metadata.discipline-batch`
tier (`core` / `situational` / `never`) and `discipline-batch-rank`. The
runbook names no members. Layered with an optional `batch_exclude` /
`batch_promote` / `batch_demote` user override. It files no outward artifact and
preserves every member's human gate.

```shell
/discipline:sweep-all   # batch re-anchor, or a session-start posture digest
```

### wait-what (one-shot communication repair)

A **declared further species**, not a corrector, and user-invoked only
(`disable-model-invocation: true`): the human is the
only party who can detect that a message did not land, so the model never
fires it. Type it the moment you notice you are skimming, the model has
drifted into jargon it invented, stacked acronyms, or explained a decision
whose premise you never saw. The re-pitch backs up as far as needed, adds the
context you were missing, talks in ASD-STE100 Simplified Technical English
(short sentences, one meaning per word, technical terms exact), and uses the
project's ubiquitous language, read through
`/domain-driven-design:ubiquitous-language lookup` when installed, degrading
silently when no glossary exists. Re-pitch means re-ground, not compress. It stays out of the batch
sweep, and a shorter-but-blunter reply is the failure it exists to avoid.

```shell
/discipline:wait-what   # that didn't land; re-pitch it
```

### hold-my-hand (standing session posture)

A **declared further species**, not a corrector and not a one-shot: invoking it
sets a delivery posture that holds for the rest of the session, until the user
ends it with a plain cancellation ("stop phasing", "normal output"). The remaining
work is cut into phases at points the user can confirm, and only the current
phase is ever on screen. A one-line count (`Phase 3 of 8`) gives the shape of
the job without showing what is in the later phases.

Each phase names where to be (machine, terminal kind, elevation, working
directory), its numbered steps with the exact commands in fenced blocks, the
expected output after each command, the common failure and its repair, and the
literal reply that advances. The assistant performs everything it can perform
before presenting, so the user's steps are only the ones it cannot do:
elevation, another machine, a vendor console, credentials, an approval that is
theirs. On the advancing reply the assistant checks what is mechanically
checkable, and a failed check produces a repair sub-phase rather than the next
phase.

It carries no `discipline-batch` tier: a sweep must never impose a delivery
posture the user did not ask for.

```shell
/discipline:hold-my-hand   # phase it, one phase at a time
```

### be-ambitious (one-shot request raise)

A **declared further species**, not a corrector, and user-invoked only
(`disable-model-invocation: true`): only you know you wanted more than you
asked for. Give it a request, or type it bare to use your previous message.
It shows the original beside a raised version and names the axes it applied:
Altitude (the goal behind the goal and a purpose line), Depth (what a top
expert would add, the rawest material, named methods, and a check outside the
model) and Range (nouns turned to verbs, fields beyond the obvious one, a
specialist's work instead of a persona). A crew or a red team appears only as
a proposal. A hard target appears only when you opt in, and then always with
an abort line. Every raised version ends with a scope fence, and nothing runs
until you accept; a request already the right size gets a one-line "no
change". Typed after work, alone or with feedback such as "too shallow", it
deepens that work instead: it answers the four depth questions, rewrites the
brief, and redoes the work from rawer material, reporting what an outside
check showed. It pauses only when the goal or scope changes, when the work
needs a decision, money or access that only you can give, or before
anything destructive or hard to undo. A leading
`depth` argument applies Depth and the outside check only. It carries no
`discipline-batch` tier.

Its eval cases in `evals/` list Write, Edit and Bash so the no-plugin arm can act
on the request. Run them with `--allow-tools Write,Edit,Bash`; without the
grant those tools are removed and the cases' "executes nothing" graders pass
whatever the model does. Add `--scaffold`: the in-progress cases seed the
earlier work on disk, and without it they run on an empty workspace.

```shell
/discipline:be-ambitious Make me a personal website   # raise this request
/discipline:be-ambitious depth Parse our export dates # deeper, not bigger
/discipline:be-ambitious This is too shallow         # deepen the work just done
```

## Consumer conventions

The correctors adapt to the consuming repo rather than imposing a source
of truth:

- **Declared discipline wins.** Each skill re-anchors the discipline the
  consuming project states in its own `CLAUDE.md` / `.claude/rules/` when
  it declares one, and audits against that text.
- **Graceful degradation.** When the consumer declares no such rules, each
  skill re-anchors a concise portable baseline it states in its own body, fully useful in a project with rich standing rules and still useful in
  one with none.
- **Citations trace to what resolved.** A finding cites the source
  actually read this session, never an assumed path.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install discipline@melodic-software
```

## Configuration

The plugin keeps no state of its own, with two exceptions: `recheck-against-upstream`'s mid-run
checkpoint to a durable topic-memory slice, when one exists, and the repository file
`/discipline:setup apply` writes. Each skill reads the conversation and the consuming project's own
instruction layer. `follow-our-standards` may fetch a remote standards source when the consumer
declares one and no local checkout exists.

The correctors themselves are zero-config. Three skills expose optional
`userConfig` scalars. The `sweep-all` runbook adds three that
override batch membership without editing any corrector, each a comma-separated
list of corrector names, empty by default (tiers run exactly as declared). And
`do-your-research` adds one that sets its fan-out tier's verification depth, and
`script-the-deterministic-work` adds `lever_scope`, which a repository can also
set for everyone:

| Option | Effect |
|---|---|
| `batch_exclude` | Drop these correctors from the batch |
| `batch_promote` | Run these situational correctors every session instead of gating them on relevance (situational-only; never/core/unknown warn and are not promoted) |
| `batch_demote` | Run these core correctors only when relevant instead of every session |
| `research_deep_verification` | `do-your-research` fan-out verification depth. `tiered` is the default and fans subagents out only over load-bearing items; `full` subagent-verifies every item. An invocation argument overrides it |
| `lever_scope` | When `script-the-deterministic-work lever-check` answers build-a-lever: `deterministic` (default) for a mechanical change only, `non-trivial` for judgment-bearing changes too, with an established codemod tool |
| `sweep_all_write_guard_enabled` | Whether the `PreToolUse` write guard (`hooks/sweep-all-write-guard.mjs`) structurally denies file writes and mutating shell commands inside armed `sweep-all` audit subagents (`true` by default) |

Set them through Claude Code's native plugin-config flow
(`/plugin configure discipline@<marketplace>`); they are personal scalars.
`lever_scope` alone also has a repository layer: the `lever_scope` key in
`discipline.yaml` in the repository's convention home, `docs/conventions` by default (schema: `schemas/discipline.schema.json`), which
wins over the option. Keys, layers and the root rule:
[`reference/config.md`](reference/config.md). `/discipline:setup check` reports the
effective configuration read-only; `/discipline:setup apply lever_scope=<value>` writes
the repository file and nothing else, so personal options stay with the native flow.
Batch membership and order otherwise live in each corrector's own colocated
tier metadata (`metadata.discipline-batch` + `discipline-batch-rank`), so changing
a shipped tier is a PR to that corrector.

### Option details

**`research_deep_verification`.** An empty value, an unexpanded `${user_config.…}` token, or an
unrecognized string all fall back to `tiered`.

**`lever_scope`.** An empty value or an unexpanded `${user_config.…}` token is unset. A value
outside the two, in either layer, is named with its file or option and that layer is dropped: an
invalid repository value resolves `deterministic`, not the user's value.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `batch_exclude` | string | *(none)* | Comma-separated corrector skill names to drop from the posture batch (for example: point-dont-copy). Overrides the corrector's own declared tier. Empty runs the tiers exactly as the correctors declare them. |
| `batch_promote` | string | *(none)* | Comma-separated situational corrector skill names to always run in the batch instead of gating them on relevance to the conversation. Situational-only: a never-tier, core, or unknown name draws a visible warning and is not promoted. |
| `batch_demote` | string | *(none)* | Comma-separated core corrector skill names to run only when relevant to the conversation instead of every session. |
| `research_deep_verification` | string | `"tiered"` | Default verification depth for do-your-research's fan-out tier. tiered (default) resolves trivial and non-load-bearing items inline and fans fresh-context subagents out only over the load-bearing ones; full subagent-verifies every inventory item. An invocation argument overrides this. |
| `lever_scope` | string | `"deterministic"` | When a change repeated across many sites gets a script or tool. deterministic (default): only for a mechanical transformation. non-trivial: for any non-trivial repeated change, using an established codemod tool. A repository's `<home>/discipline.yaml` lever_scope key overrides it. |
| `sweep_all_write_guard_enabled` | boolean | `true` | Whether the PreToolUse write guard blocks file-writing tools and mutating shell commands inside armed /discipline:sweep-all audit subagents (default: true). Disabling falls back to after-the-fact working-tree verification only. |

### How to set these

Set the options above for `discipline@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->
