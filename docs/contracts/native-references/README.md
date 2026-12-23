# Native references: presence-gated phrasing for Claude Code's own surfaces

Owner doc for **how a component in this marketplace refers to a native Claude Code surface**,
whether a built-in CLI command, a bundled skill, a plugin-backed built-in, a built-in subagent or
tool, or a session-provided skill, when that surface materially overlaps what the component does. One shape: a read-time
presence gate that routes, never an assertion that the native thing is there.

The problem this closes is specific. A marketplace skill and a native surface can do overlapping
work, and the model picks between them from descriptions alone. Silence produces duplication; a
static claim ("Claude Code ships `/doctor`, so use that") produces a false statement in every
session where the surface is gated off. Both failures are avoided by the same sentence shape.

## Boundary

This doc owns the phrasing of references **to native surfaces**. It does not own:

- **Cross-plugin references.** [`seam-phrasing`](../seam-phrasing/README.md) owns the
  gate + fallback + ownership-framing shape for optional references to *another plugin's* skill.
  Its three elements are the template this doc specializes; a native surface is not a plugin, which
  is why the specialization needs its own owner rather than a clause in that doc.
- **Whether a reference should exist at all.** That is a verdict, and verdicts live in the
  committed overlap store rendered into [`docs/native-surfaces.md`](../../native-surfaces.md).
  This doc governs the words once a verdict says a reference is warranted.
- **The record behind any upstream specific a reference depends on.**
  [`upstream-drift`](../upstream-drift/README.md) owns its shape (our decision and a pointer to
  the exact upstream section; an as-of date and recheck trigger only on a stored value) and the
  observability bar a trigger must clear.
- **Instruction economy.** [`plugin-philosophy`](../../plugin-philosophy.md) owns the rule that
  every always-loaded description is a per-session tax. This doc keeps the phrase to one clause
  because of that rule; it does not restate it.

## Why a gate, and never an assertion

Native availability varies along at least four independent axes, so any static availability
sentence is wrong somewhere by construction:

| Axis | Where it is set |
|---|---|
| Settings / environment | The `disableBundledSkills` setting and its environment twin, `skillOverrides`, and `DISABLE_DOCTOR_COMMAND` |
| Plan | The account's plan tier |
| Platform / provider | The operating system and the model provider |
| Host surface | CLI, web/cloud, VS Code, or mobile |

We treat every axis as able to remove or hide a native surface, so no component states
availability.

- **Pointer**: for the switches, see
  [`disableBundledSkills`](https://code.claude.com/docs/en/settings-reference#disablebundledskills),
  [skill visibility overrides](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings)
  and [environment variables](https://code.claude.com/docs/en/env-vars); for plan and platform
  gating, see [Commands](https://code.claude.com/docs/en/commands); for what a cloud session
  carries, see
  [What's available in cloud sessions](https://code.claude.com/docs/en/cloud-environments#what%E2%80%99s-available-in-cloud-sessions).

The consequence is the rule: **a component never states that a native surface is present, absent,
enabled, or unavailable.** It states what to do *if the surface resolves in the session*, and the
model reads its own listing to decide.

## The description phrase

The routing-effective surface is the frontmatter `description`, because descriptions load into
model context by default while bodies load only on invocation. One clause, front-loaded, matching
this grammar:

```text
When the <class> <name> <surface-noun> resolves in this session, prefer it for <native's job>;
this skill for <ours>.
```

Four required parts:

1. **The gate**: `resolves in this session`. This is the canonical, greppable token. It is a read-time condition on the model's own listing, not a claim
   about the machine. `if installed`, `always available`, `Claude Code ships`, and `is built in`
   are all wrong here: the first is the cross-plugin gate, the rest are assertions.
2. **The provenance class**: `bundled`, `built-in`, `plugin-backed built-in`, or
   `session-provided`, named in the sentence. The classes behave differently (different disable
   switches, different rosters per host), and a reader who cannot tell which one they are looking
   at cannot check the gate.
3. **The routing split**: what the native surface is preferred *for*, and what this component is
   preferred *for*. A gate with no split tells the model a thing exists without telling it when to
   pick which, which is the duplication the reference exists to stop.
4. **Self-containment**: the phrase carries its own meaning with no external lookup.

Worked example, in the shipped shape:

```text
When the bundled doctor skill resolves in this session, prefer it for the quick native
health-and-fix pass; this skill for the deep read-only install-tree inventory.
```

**Absent is not a fallback state.** Unlike a cross-plugin seam, there is nothing to degrade to: the
component's own job is the fallback, and the split sentence already says what that job is. Do not
write "otherwise this skill", which is noise the shared budget pays for.

### Budget caveat

Descriptions are subject to two limits, a per-entry length cap and a budget on the whole listing,
so we treat a baked phrase as the best available routing surface, not a guaranteed one: a phrase
may be cut short, or its whole description dropped from the listing.

- **Pointer**: for the per-entry cap, the listing budget and what overflow drops, see
  [Skill descriptions are cut short](https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short),
  [`skillListingMaxDescChars`](https://code.claude.com/docs/en/settings-reference#skilllistingmaxdescchars)
  and
  [`skillListingBudgetFraction`](https://code.claude.com/docs/en/settings-reference#skilllistingbudgetfraction).

Two obligations follow. Keep the phrase to one clause, since it spends shared budget every session
for every consumer. And where a fleet's listing plausibly overflows, the overlap store records a
per-row *phrase may be budget-dropped* caveat, so nobody later reads a baked phrase as a guarantee
that the model saw it.

### Open consideration: the bundled keep-set

A single-source, unconfirmed read of a shipped build suggests bundled entries may be exempt from
budget dropping, which would make native/marketplace routing asymmetric under pressure. It is
recorded here as an open consideration and **nothing in this convention builds on it**: no phrase,
no verdict, and no registry row may cite it until a live probe confirms it. **Recheck trigger**:
a live in-session probe confirms or refutes the exemption, or upstream documents the drop order at
the source level.

## The Boundary section

The Boundary section is the surface a verdict lands on. **A store row whose verdict is not `defer`
and whose observation is extraction-evidence lands together with its `## Boundary` section in the
component's body, in the same change.** A verdict that lives only in the store changes nothing the
model reads: the registry is a maintainer surface and shipped plugins never carry it, so until the
body says how the two surfaces relate, the overlap the row records is still silent at runtime.
The section costs nothing the description phrase costs. Bodies load only on invocation, so a
Boundary section spends no shared listing budget and changes no routing; the gate the phrase
earns (below) has no reason to hold the section back.

The section carries the conclusion: the surfaces by provenance class, the routing split, and the
mutation gate. The records behind it live in a **reference file inside the same skill**, linked
from the section with a same-plugin relative path, so the body stays short and the detail stays
reachable. That file holds our decision in our words and a pointer to the exact upstream section,
and no upstream text; a table form uses the header `| Decision | Pointer |`. A row that keeps a
stored value (a measured figure, a recorded default) adds the as-of date and recheck trigger, in a
table as `| Decision | Pointer | As of | Recheck when |`. Existing `native-*` and `bundled-*` reference
files keep the older four-part shape. Modeled on the `review` plugin's organic pattern (`/review:quality-gate`
and `/review:fanout` each carry one):

```markdown
## Boundary, the bundled `<name>` skill

<One sentence naming the surfaces and why they are conflated.>

- **`<name>` (<provenance class>)**: what it does, what it mutates, how it is invoked.
- **`<name>` (<provenance class>)**: same.

**Routing:** <when to prefer each>.

**Mutation gate:** <which invocations mutate, and the explicit opt-in they require>.
```

Six properties the section keeps:

1. **Every overlapped surface named in the section, as a code span.** `## Boundary` on its own is
   a heading any prose satisfies, and several components carry one for a surface this convention
   has no verdict on. The heading naming the surface is the preferred shape and is what the
   template above shows; a generic `## Boundary` heading is still accepted when the section text
   names the surface, which is how one section covers a component that overlaps several. Either
   way the name is a code span, so a surface whose name is also an ordinary English word (`run`,
   `design`) is never satisfied by a sentence that happens to use the word.
2. **Surfaces named by provenance class**, exactly as in the description phrase.
3. **A mutation gate per surface that mutates.** Naming an overlap without naming what it writes
   invites an unrequested mutation.
4. **One owning description, pointers elsewhere.** Where two components in the *same plugin* both
   overlap the surface, one carries the description phrase and the other points at it with a
   same-plugin relative link and adds only what is specific to itself. The rule governs
   description phrases only: a second skill may carry a Native step or a suggest sentence for
   the same surface, with a same-plugin pointer to the owner's Boundary, and never a second
   phrase. Cross-plugin pointers are forbidden.
5. **Presence-gated language throughout**: the body inherits the description's gate; it never
   promotes a surface to available because the body is longer.
6. **Upstream specifics are pointed at, never restated**: each carries a section-anchored
   pointer, per [`upstream-drift`](../upstream-drift/README.md).

## Self-containment: shipped plugins never cite the registry

The overlap store and [`docs/native-surfaces.md`](../../native-surfaces.md) live in this
repository. A plugin installed from the marketplace does **not** have them: a citation would be a
broken reference at install time, and the reader would be routed to a file that does not exist.

So: baked text repeats what it needs and cites nothing outside its own plugin. The registry is a
maintainer surface: it records the verdict, the evidence, and the trigger that would change them;
the component carries the conclusion. The parity check enforces the forward direction
mechanically: every baked line traces back to a store row, and a claimed Boundary section must name
that row's surface rather than merely carry the heading. In the other direction the two baked
surfaces differ. A row without its Boundary section is a defect the self-check fails on, because
the section costs nothing and can always land in the change that adds the row; a row without a
description phrase is legal pending state, because the phrase is the budget-priced,
routing-affecting half and earns its separate gate.

## Enforceability

Classified per `melodic-software/standards` `standards/engineering/enforceability-tiers.md`:

| Judgment | Tier |
|---|---|
| A baked native reference traces to a store row | **Deterministic**: built, as the overlap self-check's store↔baked-line parity pass |
| Every non-`defer` extraction-evidence row has its Boundary section (`baked.boundary_section` true, and a `## Boundary` section in the component naming that row's surface as a code span) | **Deterministic**: built, in the same self-check, as a blocking problem (exit 1). The tier carries no advisory grade: advisory belongs to detect-then-judge, where a tool narrows a set a human then rules on, and nothing here needs a ruling. A consumer gate passes a degraded run because degraded reports what this repository cannot fix by editing its own files; a missing section is fixable in the change that adds the row |
| Every store row carries a recheck trigger and a class-tagged observation record | **Deterministic**: built, in the same self-check |
| The phrase uses the presence gate rather than an availability assertion | **Deterministic**: built. The overlap self-check flags a description that names a bundled or built-in surface behind a presence condition with no gate token. Deciding whether some other sentence asserts availability remains a judgment about meaning; the built check is the greppable candidate, and it blocks as an advisory (exit 3), not as a store defect |
| A `wrap` row's Native step and a `suggest` row's sentence trace to the store | **Deterministic**: built, in the same self-check. Forward parity looks for the heading `## Native step: <name> (<class>)` and for the sentence shape `If /<name> is available in your session (`. Reverse parity scans bodies for that sentence shape only, never the bare phrase |
| The routing split is the right one | **Reasoning-only**: it is the verdict, and verdicts are human-gated by design: a person or a session acting on the owner's recorded direction writes each one, never an unattended run |

## Adopters

| Surface | What it carries |
|---|---|
| `/harness-ops:audit-install-state` | `## Boundary` section for the bundled `doctor` skill (verdict `complementary`); no description phrase |
| `/review:quality-gate` | Description phrase, `## Boundary` section and two `## Native step` sections for the bundled `code-review` skill and the plugin-backed built-in `security-review` command; the section also carries a suggest sentence for `/ultrareview` |
| `/review:fanout` | `## Boundary` section for the bundled `/code-review` command and the managed Code Review service; no description phrase |
| `/harness-config:audit-instructions` | `## Boundary` section for the bundled `claude-api` skill's `prompt-audit` subcommand (verdict `complementary`, composite posture), pointer records in the skill's own reference file; a description phrase for `claude-api`. A second `## Boundary` section for the bundled `doctor` skill's `prompt-audit` (integration `suggest`) |
| `/evals:methodology` | `## Boundary` section for the bundled `claude-api` skill's `hillclimb` and `build-eval` subcommands (verdict `complementary`); a description phrase routing the model-and-effort sweep to `hillclimb`; detail in the skill's eval-design reference |
| `/playbooks:fable-5` | `## Boundary` section for the bundled `claude-api` skill as the live-facts and cost-audit surface its chapters defer to (verdict `complementary`); a description phrase for its `route` row; detail in the pack's prompt-caching reference chapter |
| `/review:security-review` | Description phrase + `## Boundary` section for the plugin-backed built-in `security-review` command (verdict `complementary`, CI lane versus session pass); pointer records in the skill's `reference/` file |
| `/code-tidying:tidy`, `/code-tidying:batch-simplify` | Description phrase + `## Boundary` section in each for the bundled `simplify` skill (verdict `complementary`, diff-anchored versus lane- and sweep-anchored); `batch-simplify` also carries a `## Native step` (integration `wrap`); detail in each skill's reference or context file |
| `/testing:run-e2e` | description phrase, `## Boundary` section and `## Native step` for the bundled `run` skill (verdict `complementary`, integration `wrap`; a look versus evidenced verification); detail in the skill's context file |
| `/harness-ops:audit-performance`, `/harness-ops:audit-skill-visibility` | `## Boundary` sections for the bundled `doctor` skill (and `/skill-doctor` for the second), verdict `complementary`; the second also carries the description phrase for `/skill-doctor`; detail in each skill's `reference/` file. `/harness-ops:audit-performance` also carries a `## Boundary` section with a suggest sentence for `/heapdump` (a high-memory case; share only the `-diagnostics.json`) |
| `/harness-ops:changelog`, `/harness-ops:known-issues` | `## Boundary` sections with suggest sentences for `/release-notes` (end of `fetch`) and the bundled `debug` skill (Claude Code misbehaving in this session); `known-issues` also routes a newly found Claude Code defect to the built-in `SendFeedback` tool before `create` (integration `route`); verdict `complementary`, no description phrases |
| `/visualization:visualize` | `## Boundary` section with a suggest sentence for the model-disabled bundled `design` skill (integration `suggest`, verdict `complementary`, user-run canvas versus a chosen form and medium); no description phrase for it; detail in the catalog spoke. The same section covers the built-in `ClaudeDesign` tool (integration `route`, verdict `complementary`, an existing claude.ai/design project versus this skill's own render), with a description phrase and detail in the skill's `context/` file |
| `/visualization:present` | `## Boundary` section with a suggest sentence for the model-disabled bundled `slides` skill (integration `suggest`, verdict `complementary`, a brief published straight to a Slides Artifact versus an outline record and a gated deck); offered only after the skill's own publish gate passes a K0 or K1 deck; no description phrase |
| `/prototype:explore-directions` | One `## Boundary` section covering three surfaces: the model-disabled bundled `design` skill with a suggest sentence (integration `suggest`, verdict `complementary`, user-run canvas versus throwaway mockup; no description phrase for it), the built-in `ClaudeDesign` tool (integration `route`, verdict `complementary`, an existing claude.ai/design project versus throwaway variants) with a description phrase, and the marketplace `playground` plugin; detail in the skill's `reference/boundaries.md` and its other `reference/` files |
| `/source-control:commit`, `/source-control:pull-request`, `/source-control:babysit-prs` | `## Boundary` sections for the bundled `commit` and `pr` skills and `/commit-push-pr` (integration `route`, in both `commit` and `pull-request`), and `/autofix-pr` (`suggest`, in both `pull-request` and `babysit-prs`); verdict `complementary`, detail in each skill's `reference/` file; `commit` and `pull-request` carry one description phrase each for their `route` rows |
| `/harness-config:draft-auto-mode-rules`, `/harness-config:audit-permission-state`, `/harness-config:audit-permission-grants`, `/harness-config:audit` | `## Boundary` sections for `/auto-mode-setup` (`suggest`), the bundled `fewer-permission-prompts` skill (`route`) with `/permissions` (`suggest`, in both permission audits), and the bundled `update-config` skill (`route`); verdict `complementary`; `audit-permission-state` and `audit` carry one description phrase each for their `route` rows |
| `/bugs:write`, `/github:advise`, `/harness-memory:stateless` | `## Boundary` sections for `/bug`, `/install-github-app`, and `/memory` (integration `suggest`, verdict `complementary`); detail in each skill's `context/` or `reference/` file; no description phrase |
| `/verification:confirm`, `/implementation:implement-dispatch`, `/debugging:debug` | `## Boundary` sections for the model-disabled bundled `verify`, `batch`, and `debug` skills (integration `suggest`, verdict `complementary`); no description phrase |
| `/discovery:research` | `## Boundary` section for the bundled `deep-research` workflow (integration `route`, verdict `complementary`: one question for the person versus a graded artifact a later stage reads); detail in the skill's `reference/` file; no description phrase |
| `/harness-ops:observability`, `/context-budget:audit` | `## Boundary` sections for the bundled `explain-usage` skill (integration `route`, verdict `complementary`); each carries a description phrase for its `route` row; `/context-budget:audit` also carries a `## Boundary` section for `/context` (integration `suggest`, no description phrase) |
| `/session-flow:orient`, `/session-flow:continue-in-background`, `/session-flow:retro` | `## Boundary` sections for `/recap`, for `/subtask`, `/fork` and `/background`, and for `/insights` (integration `suggest`, verdict `complementary`); no description phrase |
| `/planning:draft-goal-condition`, `/planning:plan` | `## Boundary` sections for `/goal` and `/plan` (integration `suggest`, verdict `complementary`); no description phrase |
| `/instruction-placement:migrate` | `## Boundary` section for the plugin-backed built-in `cc-plugin-agents-md` plugin (integration `route`, verdict `complementary`, the loader of `AGENTS.md` versus the migration into it); detail in the skill's `reference/sources.md`; no description phrase |
| `/discovery:read-docs` | Description phrase + `## Boundary` section for the bundled `claude-code-docs` skill (integration `route`, verdict `complementary`, a quick answer about a Claude Code feature versus a named page's own text); detail in the skill's `reference/` file |
| `/docs-hygiene:write-for-agents` | Description phrase + `## Boundary` section for the built-in `init` command (integration `route`, verdict `complementary`, a starter CLAUDE.md versus writing and trimming agent markdown); records in the skill's `reference/native-init.md` |
| `/discovery:explore`, `/planning:plan`, `/firecrawl:firecrawl` | `## Boundary` sections for the built-in `Explore` and `Plan` agents and the built-in `WebFetch` and `WebSearch` tools (integration `route`, verdict `complementary`); the `discovery:explorer` agent's `Explore` row is registry-only; detail in each skill's `reference/` or `context/` file; no description phrase |

Applying **description phrases** fleet-wide is a reserved, separately gated sweep: one plugin per
unit, each running apply, verify, PR, close, never a single fleet-wide edit, because each phrase
affects routing and spends shared budget. **Boundary sections** are not routing-affecting and spend no budget, so
Boundary-only baking may land across several plugins in one change; the unit rule does not apply
to it.

## Runtime relationship

`verdict` says whether the surfaces overlap. `integration` says what a component does about it
at runtime. Every store row carries one of `route`, `wrap`, or `suggest`.

| Class | Values |
|---|---|
| `builtin-command` | `route` or `suggest`. Never `wrap`: a built-in command is not invoked by the Skill tool |
| `bundled-skill` | `route` or `wrap` |
| `bundled-skill` carrying `model-invocation-disabled` | `suggest` only. The model never lists the surface, so a route phrase is dead text. The marker is set from the registration the row's evidence names, never from the bare name |
| `bundled-workflow` | `route` or `suggest`. Never `wrap`: the Native step invokes through the Skill tool, and a workflow is not a skill |
| `plugin-backed-builtin` | `route` or `wrap` |
| `marketplace-plugin` | `route` or `wrap`. The wrap grammar for this class is seam-phrasing's, not the Native step below |
| `session-skill` | `route` only |
| `builtin-agent`, `builtin-tool` | `route` only. The model reaches a built-in subagent through the Agent tool's `subagent_type` and a built-in tool by its name, never through the Skill tool, so nothing wraps one; neither is a command a person types, so nothing suggests one |
| verdict `defer` | `route`, and this wins over the class, including a model-disabled bundled skill. Nothing is baked from a defer row |

A `suggest` row on a `bundled-skill` carrying `model-invocation-disabled` carries no description phrase
(`baked.description_phrase` false): the body's suggest sentence is the only baked line, and the
`harness-ops:audit-native-overlap` self-check fails the combination.

A `wrap` or `suggest` row carries an evidence line naming the observed invocation mode. Skill-tool
reach is per surface; the class rules are a floor.

## The Native step (wrap)

A `wrap` row bakes a body section, not a second description phrase. The heading is literal:

```text
## Native step: <name> (<class>)
```

In order, the section carries:

1. The gate token `resolves in this session`.
2. The identity check by class. Bundled: the name is in the listing; invoke by alias where the
   Skill tool resolves one; check the description as advisory. A description that reads as a
   different surface is a likely user or project shadow, so skip with a warning, except where
   the bundled surface itself defers to a project skill of the same name, as `run` does. A name
   with no description, which `name-only` and budget overflow both produce, is invoked with a
   stated "identity confirmed by name alone" warning. Plugin: the namespaced form, plus
   marketplace provenance when the CLI resolves it.
3. The mutation clause. A mutating surface may be wrapped only where the wrapping skill's own
   contract mutates the same thing, the invocation passes an explicit scope or report-only
   argument, the skill fingerprints what the surface may write before the step and diffs after,
   and an unexpected diff is reported as "mutation detected after a scoped invocation", with the
   run exiting degraded.
4. The invocation form, and what this skill adds before or after the native step.
5. The skip-and-report contract for `did not resolve in this session`, invocation refused (the
   report names the reason and never retries: not in the session's skills allowlist, disabled
   for model invocation by `disableBundledSkills` or `skillOverrides`, or a permission deny,
   which is alias-aware), identity mismatch, mutation detected, and resolved but degraded (the
   surface ran a weaker procedure and said so; the wrapper relays that disclosure and never
   restates the step as the full procedure). Each state names the axis line `settings or
   environment, plan, platform or provider, host surface` and the enable path.
6. A note that the wrapped body enters context once and stays there.
7. The `--unattended` flag, accepted anywhere in the arguments and passed by the caller, under
   which the skill records instead of asks and never invokes a mutating surface. Its spelling
   and placement follow
   [`skill-argument-shape`](../skill-argument-shape/README.md).

## The suggest sentence

A `suggest` row addresses the person, not the model. The sentence shape is:

```text
If /<name> is available in your session (<basis>) and native suggestions are on (<config pointer>), run it for <job>.
```

`<basis>` names the surface's own gate and links a same-file upstream-drift record for it (our
decision and a pointer to the section defining the gate). For
`/doctor` the basis names `DISABLE_DOCTOR_COMMAND` or a `skillOverrides` entry and not
`disableBundledSkills`; for every other bundled skill it names `disableBundledSkills` as well. Place the sentence at the start of the run when the
surface covers everything the skill does, and at the end when coverage is partial. A
model-disabled bundled skill is suggested as `/<name>` exactly as a built-in command is. The
wording is "reserved for the person to run", never "cannot be invoked" as an absolute.

**Who sees it.** A plugin that carries a suggest sentence declares a `native_suggestions` setting,
`off` (the default) or `on`, resolved per key through the
[config cascade](../config-cascade/README.md): the plugin's `userConfig` option, then the team
`<home>/<plugin>.yaml`, then the personal `<home>/<plugin>.local.yaml`, the later layer winning,
with `<home>` and the file layers resolved as the plugin's config doc resolves its other keys (a
plugin whose doc rules out a personal layer names none). An invalid value is named with its file,
key and value and that layer is dropped: a valid higher layer still wins, otherwise `on`; a lower
layer's value is never used
([invalid value](../config-cascade/README.md#the-layers)).
Two plugins ship another default: `context-budget` uses `on`, because its suggested commands are the
answer the person asked for, and `planning` uses `auto`, which lets each skill pick. Before Claude
Code 2.1.334 an option's default does not reach a skill, so a setting no layer holds resolves `on`.
`<config pointer>` links where the plugin documents the key. The skill body carrying the
sentence states that resolution with the literal token `${user_config.native_suggestions}`: Claude
Code substitutes a plugin option's value into skill content only where that token appears
([plugins reference](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value)),
so without it the model never sees the per-user value. `off` shows nothing, not even a note that a suggestion was skipped or why. A run
called with `--unattended` neither suggests nor attempts a surface reserved for the person: it
writes one line in its output instead, `Withheld suggestion (unattended): /<name>`, and never asks.
The setting covers suggest sentences only: route phrases and Native steps are unaffected. The
overlap self-check fails (exit 1) a skill that carries a suggest sentence without the token, and a
plugin carrying one whose `plugin.json` declares no `native_suggestions` option.

The suggest token `is available in your session (` differs from the route token `resolves in
this session` by design: the route token is a condition the model observes in its listing, and
the suggest token is one the person checks. It is not the rejected assertion phrasing `always
available`. Parity keys on the sentence shape, so unrelated prose that merely says "available
in your session" is not a suggest sentence.

## Versioning

Changing a required part of the description phrase, the canonical gate token, or an enforceability
verdict is a major change to this contract; additive guidance is minor; clarification is a patch.
Version history lives in [`CHANGELOG.md`](CHANGELOG.md), which landed with the first recorded
change; the doc's README-only original state reads as 1.0.

## External authority

- `https://code.claude.com/docs/en/skills.md`: description loading, the per-entry cap, and the
  listing budget's drop behavior.
- `https://code.claude.com/docs/en/settings-reference.md`,
  `https://code.claude.com/docs/en/env-vars.md`: `disableBundledSkills`, `skillOverrides`,
  `skillListingMaxDescChars`, `skillListingBudgetFraction`, and the env twins.
- `https://code.claude.com/docs/en/commands.md`,
  `https://code.claude.com/docs/en/cloud-environments.md`: plan/platform gating and per-host
  roster differences.

Upstream publishes no convention for deferring to its own surfaces (absence checked against the
pages listed above and `https://code.claude.com/docs/llms.txt`), which is why this repository owns
one. Recheck trigger: a Claude Code docs page publishes guidance on how a plugin
should refer to native surfaces.
