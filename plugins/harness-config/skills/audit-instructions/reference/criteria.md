---
version: 1.37.0
last-updated: 2026-12-21
---

# Instruction-Audit Criteria

## Contents

- [Sources](#sources)
- Checks
  - [I1: Line-necessity bar](#i1-line-necessity-bar)
  - [I2: Length and skimmability](#i2-length-and-skimmability)
  - [I3: Broad-applicability placement](#i3-broad-applicability-placement)
  - [I4: Inferable or redundant content](#i4-inferable-or-redundant-content)
  - [I5: Rule-to-hook or delete](#i5-rule-to-hook-or-delete)
  - [I6: Bare prohibition to positive reframing](#i6-bare-prohibition-to-positive-reframing)
  - [I7: Reason with the request](#i7-reason-with-the-request)
  - [I8: Model-era re-audit](#i8-model-era-re-audit)
  - [I9: Example hygiene](#i9-example-hygiene)
  - [I10: Reasoning-echo directives](#i10-reasoning-echo-directives)
  - [I11: CLI over MCP where equivalent](#i11-cli-over-mcp-where-equivalent)
  - [I12: Stale or misattributed harness-capability claim](#i12-stale-or-misattributed-harness-capability-claim)
  - [I13: Citation form that does not load](#i13-citation-form-that-does-not-load)
  - [I14: Retrieval of an already-loaded surface](#i14-retrieval-of-an-already-loaded-surface)
  - [I15: Cross-surface instruction conflict](#i15-cross-surface-instruction-conflict)
  - [I16: Definition-site locality](#i16-definition-site-locality)
  - [I17: Thinking disabled where the model forbids it](#i17-thinking-disabled-where-the-model-forbids-it)
  - [I18: Thinking blocks altered on the way back to the model](#i18-thinking-blocks-altered-on-the-way-back-to-the-model)
  - [I19: Restated external benchmark figure with no recheck trigger](#i19-restated-external-benchmark-figure-with-no-recheck-trigger)
  - [I20: Prefilled assistant response](#i20-prefilled-assistant-response)
  - [I21: Effort level pinned across a model change with no re-sweep](#i21-effort-level-pinned-across-a-model-change-with-no-re-sweep)
  - [I22: Model-routing doctrine with no baseline named](#i22-model-routing-doctrine-with-no-baseline-named)
  - [I23: Context-budget directive to stop, summarize, or hand off](#i23-context-budget-directive-to-stop-summarize-or-hand-off)
  - [I24: Instruction relying on silent generalization](#i24-instruction-relying-on-silent-generalization)
  - [I25: Sampling parameter prescribed where the model rejects it](#i25-sampling-parameter-prescribed-where-the-model-rejects-it)
  - [I26: Generic negative steering on open-ended design briefs](#i26-generic-negative-steering-on-open-ended-design-briefs)
  - [I27: Effort lowered to shorten the response](#i27-effort-lowered-to-shorten-the-response)
  - [I28: Over-aggressive trigger emphasis and blanket tool defaults](#i28-over-aggressive-trigger-emphasis-and-blanket-tool-defaults)
  - [I29: Body prose that restates the always-in-context description, or a sibling section](#i29-body-prose-that-restates-the-always-in-context-description-or-a-sibling-section)
  - [I30: Dated verification stamp with no recheck trigger](#i30-dated-verification-stamp-with-no-recheck-trigger)
  - [I31: Migration-relative phrasing in skill bodies and the files they load](#i31-migration-relative-phrasing-in-skill-bodies-and-the-files-they-load)
  - [I32: Routing text that names a skill that does not resolve](#i32-routing-text-that-names-a-skill-that-does-not-resolve)
  - [I33: Sibling-file meta-commentary](#i33-sibling-file-meta-commentary)
  - [I34: Maintainer rationale inside model-facing YAML comments](#i34-maintainer-rationale-inside-model-facing-yaml-comments)
  - [I35: Settled-answers instruction where later steps revise earlier ones](#i35-settled-answers-instruction-where-later-steps-revise-earlier-ones)
  - [I36: Tool-discouraging language](#i36-tool-discouraging-language)
  - [I37: Harness text after every tool result](#i37-harness-text-after-every-tool-result)
  - [I38: Progress-update suppressor](#i38-progress-update-suppressor)
  - [I39: Contradiction inside one file](#i39-contradiction-inside-one-file)
  - [I40: Own-repository history reference in an agent definition](#i40-own-repository-history-reference-in-an-agent-definition)
  - [I41: Unneeded text in an agent definition](#i41-unneeded-text-in-an-agent-definition)
  - [I42: Rigid step script for judgment work in an agent definition](#i42-rigid-step-script-for-judgment-work-in-an-agent-definition)
  - [I43: Code-ownership grant with no diff-and-summary review](#i43-code-ownership-grant-with-no-diff-and-summary-review)
- [Stopping condition](#stopping-condition)
- [Out-of-catalog defects](#out-of-catalog-defects)
- [AGENTS.md content-home advisory](#agentsmd-content-home-advisory)
- [Output format](#output-format)

The checks the `audit-instructions` skill runs, seeded from current official prompting doctrine.
Each check carries an evidence tier, an authority tag, a default severity, its surface
applicability, and one decisive source line (point-don't-copy: the full doctrine lives at the
cited URL, not restated here).

**Recheck triggers.** Treat these as staleness signals and re-verify the catalog against live
docs when any fires: a new frontier model release; **a change to any page listed under Sources
below**. Every check that cites a source cites one of those pages, so the trigger set is the source
set. Naming a subset would leave the harness-behavior rows depending on pages nothing watches. A
row whose Source line reads `none` for a categorical absence, where no official page states the
rule, has nothing of its own to go stale; a sourceless row that instead calibrates against page
content (the Stopping condition's carve-out phrasing) is staled by the pages it calibrates against,
which the catalog-wide trigger already covers. One staleness event fires the whole catalog, not the
check that noticed it. Model-specific pages, the per-model prompting guides under Sources, are
superseded on each model generation.

**Per-row verification stamps.** A row whose firing rule acts on a volatile upstream *literal*,
such as a level name, a model range, or a type predicate, keeps that literal as its own setting and
additionally carries the record that decision needs: the decision in our words, a pointer to the
exact upstream section, an as-of date, and a recheck trigger naming an observable event, with no
upstream text (the shape is `docs/contracts/upstream-drift/README.md` in this monorepo; in a
standalone install those parts, not the path, are the requirement). A row whose Source line only
names its page and section, and whose firing rule acts on no such literal, carries no stamp: the
catalog-wide trigger already covers it.

A per-row stamp **supplements** the catalog-wide trigger above; it never replaces or narrows it.
The catalog trigger already fires every row on any Sources change, so a per-row trigger adds no
coverage the Sources set lacks, since a value change on a Sources page *is* a change to that page. What
it adds is **specificity about what to re-read**: it names the literal that row restates and the
event that would move it, so a re-verification pass goes straight to that value instead of
re-reading the page to find what mattered. **Where the two disagree, the catalog trigger wins**,
because it is the wider one and a staleness signal is not something to resolve by picking the
narrower authority.

The requirement **binds on touch**, per the convention above: rows predating this rule keep their
citations as they are and adopt the record parts the next time they change. A missing stamp on an
older row is therefore not itself a defect in this catalog.

**Source lines name, never quote.** A row's Source line names the page and the section that
documents its mechanic; the firing rule above it is this catalog's decision, in its own words, and
works without a live fetch. Read the section's wording at the page.

**Admission.** A row's observable must be **anchored to text that is present**. A check detects a
passage a surface actually contains: either what it says, or an attribute it lacks while saying it.
I6 (a prohibition carrying no rationale marker) and I7 (a request stating no motivation) are the
anchored form: each names a line you can point at and judges what is missing *from that line*. What
is refused is the **unanchored** form, an obligation that a surface *should say* something, where
the finding points at no passage at all and the population is every file lacking the pattern. A
proposed Detect clause reading "a surface that does not …", with no passage to cite, is refused on
shape before its source is weighed, however well sourced. Such guidance routes to doctrine or to a mechanism instead, and an audit that
declines a row on this ground says where it routed, so "no row" never reads as "not covered".

**Axes.** Three orthogonal axes, never conflated:

- **Evidence tier**: `mechanical` (pattern-detectable by static reading) or `behavioral` (ground
  truth is observed model behavior, so findings ship as proposals verified per Deletion tiers,
  never confident removals).
- **Authority**: `ANTHROPIC-DOCS` (official documentation), `TALK` (a recorded talk), `OPINION`
  (a practitioner's stated practice), or `HOUSE` (a session-knowledge defect this catalog defines
  itself; it has no external page to cite, and it is on by default because its ground truth is the
  surface's own text rather than a model-era claim). A closed four-value set.
- **Severity**: `error` / `warning` / `info`.

**Model scoping.** A check or row sourced from a single model's guide is annotated
`Model scope: <version>[, <version> ...]` and fires only when the run's resolved target
model (the skill body owns `--target-model` resolution) exactly matches one of the listed tokens;
otherwise it is inert and the report lists it as
`skipped-for-target`. **The match is exact string equality of the normalized version token**
(e.g. `opus-5`): a point release or a dated full model ID does not auto-match a base-version scope.
Model guides are calibrated per version, and successive guides have reversed each other, so a
near-miss target skips the row (reported `skipped-for-target`, naming the near-miss) rather than
inheriting a sibling version's doctrine. The scope value is data: no check body branches on a
model name in prose. Promotion to fleet-wide (unscoped) happens only through the gate: an
authoritative model-agnostic upstream doc states the claim, OR multiple model guides converge on
it. Unannotated checks are model-agnostic and always fire.

**Tokens of models that are no longer current.** A scope token stays while Claude Code can still
put a session on its model by fallback. On 2026-12-21 that held for `opus-5-5`, `sonnet-5-5`,
`opus-5`, `opus-4-8` and `sonnet-5`, so no row drops one (Opus 5.6 and Sonnet 5.6 are the current
Opus and Sonnet models; Opus 5.5 and Sonnet 5.5 stay as fallback targets on `cryptanalysis`,
`frontier_llm`, and `bio`). The newest Fable model is Fable 5.2 (`fable-5-2`), but `fable-5`
and `fable-5-1` stay too: Claude Code still selects Fable 5 and Fable 5.1 by model ID, and its
`fable` alias resolves to Fable 5 in Claude apps gateway sessions. Each row scoped to a fallback
token, or to `fable-5` or `fable-5-1`, carries a "Re-justified" line saying why its scope neither
drops nor widens to another current model.

- **Pointer**: for the fallback targets, see
  [model configuration: automatic model fallback](https://code.claude.com/docs/en/model-config#automatic-model-fallback);
  for which Fable models are selected by alias and which by model ID, see
  [model configuration: work with Fable](https://code.claude.com/docs/en/model-config#work-with-fable)
  and [model configuration: model aliases](https://code.claude.com/docs/en/model-config#model-aliases).
- **As of**: 2026-12-21
- **Recheck trigger**: a model leaves Claude Code's model page, which retires its token in every
  row that names it; Fable 5 or Fable 5.1 stops being selectable by model ID there; or the `fable`
  alias stops resolving to Fable 5 in gateway sessions.

**`OPINION` enablement.** Enablement attaches to *detection*, never to advice, and splits on what a
rule does:

- An `OPINION` check that **emits** findings is **off** on bare invocation, enabled only by the
  explicit `--opinion` argument, capped at `info`, and never fix-applied. An unconfirmed
  practitioner preference does not get to mutate a consumer's instruction corpus under the same
  banner as documented doctrine.
- An `OPINION` rule that **withholds** findings is **on** by default, disabled only by an explicit
  opt-out. Defaulting a suppressor off would not make the audit more conservative. It would delete
  the only bound on the checks it moderates.
- `OPINION`-derived *advice* inside a backed check's Remediate line follows that check's enablement
  and severity, because the detection is the host's and is backed. It is labeled inline as
  `OPINION`-derived and is never fix-applied.

Every run reports one line naming how many `OPINION`-tier checks were available, how many did not
run, and the argument that enables them, because an off-by-default tier nobody can find is shipped
in name only.

**Surface partition.** Checks I1–I5 are the instruction-memory hygiene layer: they apply on non-memory surfaces (skill bodies, agent definitions, hook instruction text, output styles); on memory-layer surfaces (CLAUDE.md, a natively read AGENTS.md, CLAUDE.local.md, `.claude/rules/`, `~/.claude/rules/`) their findings route to the `harness-memory` plugin's `audit` skill when it is enabled, and fall back to the official include/exclude guidance (I1–I5 source below) when it is not. Checks I6–I12, I16–I28, I30, and I35–I39 apply to all surfaces, and I43 to the memory layer. I15 also applies to all surfaces, but its unit is a pair, so Phase B2 answers it rather than a per-surface lane. I13, I14, I29, I31, I32, I33, I34, and I40–I43 name narrower surface sets in their own rows, and a lane runs each only on the surfaces its row names.

## Sources

- Claude Code best practices: <https://code.claude.com/docs/en/best-practices>
- Prompting best practices:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices>
- Prompting Claude Fable 5:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5>
- Prompting Claude Opus 5:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5>
- Prompting Claude Fable 5.1:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1>.
  The `fable-5-1` widenings below rest on it; the bundled `claude-api` skill's record lives in
  [bundled-claude-api.md](bundled-claude-api.md).
- What's new in Claude Fable 5.1 (its refusal categories, for I10):
  <https://platform.claude.com/docs/en/models/fable-5-1/whats-new-fable-5-1>
- Prompting Claude Fable 5.2 (the `fable-5-2` widenings and declines below):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2>
- What's new in Claude Fable 5.2 (its behavior differences and refusals):
  <https://platform.claude.com/docs/en/models/fable-5-2/whats-new-fable-5-2>
- Prompting Claude Opus 5.6 (the `opus-5-6` widenings and declines below):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start>
- What's new in Claude Opus 5.6 (its breaking changes, behavior differences, and refusals):
  <https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#breaking-changes>
- Claude Opus 5.6 migration guide (its thinking, sampling, prefill, and prefix-check rules):
  <https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#all-breaking-changes>
- Prompting Claude Sonnet 5.6 (the `sonnet-5-6` widenings and declines below):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start>
- What's new in Claude Sonnet 5.6 (its breaking changes, behavior differences, and refusals):
  <https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#breaking-changes>
- Claude Sonnet 5.6 migration guide (its thinking, sampling, prefill, and prefix-check rules):
  <https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#breaking-changes>
- Prompting Claude Sonnet 5.5 (the `sonnet-5-5` rows and widenings below):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5>
- Prompting Claude Haiku 5.5 (the `haiku-5-5` widenings and declines below):
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5>
- Prompting Claude Opus 5.5:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5>
- Getting the most out of Opus 5.5 in Claude and Claude Code (vendor blog, published 2026-09-22).
  Not a pointer (correlate only): the docs pointer is Prompting Claude Opus 5.5 above, and the
  citing rows keep that guide's `ANTHROPIC-DOCS` Authority;
  correlate with <https://claude.dev/blog/getting-the-most-out-of-opus-5-5/>
- Prompting Claude Sonnet 5:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5>
- Prompting Claude Opus 4.8:
  <https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8>
- The new rules of context engineering for Claude 5 generation models (vendor blog, published
  2026-07-24). Not a pointer (correlate only): the docs pointer is Prompting best practices above,
  for I6 and I15, whose rows keep the `ANTHROPIC-DOCS` Authority of their documentation sources, so
  the closed four-value Authority set above is unchanged;
  correlate with <https://claude.dev/blog/the-new-rules-of-context-engineering-for-claude-5-generation-models/>
- Unhobbling agent harnesses (vendor blog, published 2026-12-08). Not a pointer (correlate only):
  I8-a, I8-h and I28 keep the `ANTHROPIC-DOCS` Authority of their documentation sources. I8-h and
  I28 keep the docs' models, conditions and framing; I8-a carries its Opus 5 source forward to
  `opus-5-5` and `fable-5-2` by the carry-forward its row records. The post's wider claims stay in
  its record
  (`docs/upstream/claude-dev-unhobbling-agent-harnesses.md` in this monorepo); correlate with <https://claude.dev/blog/unhobbling-agent-harnesses/>
- Memory (CLAUDE.md, a natively read AGENTS.md, rules, auto memory):
  <https://code.claude.com/docs/en/memory>
- The `.claude` directory: <https://code.claude.com/docs/en/claude-directory>
- Skills (what loads when, how supporting files are referenced, the listing budget,
  invocation-control fields): <https://code.claude.com/docs/en/skills>
- How features layer (per-surface precedence):
  <https://code.claude.com/docs/en/features-overview#understand-how-features-layer>
- Routing between surfaces:
  <https://code.claude.com/docs/en/features-overview#compare-similar-features>
- Context window (what survives compaction): <https://code.claude.com/docs/en/context-window>
- Hooks (handler types, and which events inject handler output into context):
  <https://code.claude.com/docs/en/hooks>
- Refusals and fallback (`reasoning_extraction`, and the classifier-category set it belongs to):
  <https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback>
- Introducing Claude Fable 5 and Claude Mythos 5 (which models carry the safety classifiers):
  <https://platform.claude.com/docs/en/about-claude/models/introducing-claude-fable-5-and-claude-mythos-5>
- Thinking (the sanctioned reasoning-visibility path, the `display` field, the thinking-block
  round-trip protocol, the per-model table of accepted `thinking` values including `between_tools`,
  the models that reject a thinking-disable outright or non-default sampling parameters, and what a
  thinking or effort change does to the cache prefix):
  <https://platform.claude.com/docs/en/build-with-claude/thinking>
- Steering thinking (the turn-validation relaxation, and the models that still enforce a leading
  thinking block):
  <https://platform.claude.com/docs/en/build-with-claude/thinking-steering-and-cost>
- Troubleshooting thinking (the per-request 400s, the models the effort restriction covers, and the
  internal-tag leakage a don't-think directive worsens):
  <https://platform.claude.com/docs/en/build-with-claude/thinking-troubleshooting>
- Model migration guides. The migration-guide URL is an index of per-model guides
  (<https://platform.claude.com/docs/en/about-claude/models/migration-guide>); I25 cites the Fable
  5.1 guide's section on migrating from Claude Opus 5:
  <https://platform.claude.com/docs/en/models/fable-5-1/migration-guide#migrating-from-claude-opus-5-to-claude-fable-5-1>.
  The model ranges that reject manual extended thinking (I17-c) and non-default sampling
  parameters (I25) are read from Thinking, above.
- Claude Sonnet 5 model page, "Good to know" (the sampling-parameter constraint on the Sonnet class):
  <https://platform.claude.com/docs/en/models/sonnet-5/overview#good-to-know>
- Effort (the levels, the default level's equivalence to omitting the parameter, the carry-over sweep
  advice, and where thinking may not be disabled):
  <https://platform.claude.com/docs/en/build-with-claude/effort>
- Model configuration (the harness-side thinking-display and thinking-disable surfaces, which effort
  levels each surface accepts, the per-model calibration of the effort scale, and the
  adaptive-reasoning / fixed-thinking-budget partition):
  <https://code.claude.com/docs/en/model-config>
- Settings reference (the `effortLevel` value set):
  <https://code.claude.com/docs/en/settings-reference#effortlevel>
- Environment variables (`CLAUDE_CODE_EFFORT_LEVEL`, `MAX_THINKING_TOKENS`, and
  `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` with the models it reaches):
  <https://code.claude.com/docs/en/env-vars>; read it whole per the
  [fetch route](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#reading-the-basis-the-fetch-route),
  because a summarizing fetch truncates this page well before these rows
- Prompt caching (what belongs to the cache key): <https://code.claude.com/docs/en/prompt-caching>
- Errors (what Claude Code sends, or reports, when thinking is off at an effort level the model
  refuses with it): <https://code.claude.com/docs/en/errors>
- CLI reference (`claude doctor` and the other terminal forms):
  <https://code.claude.com/docs/en/cli-reference>
- Subagents (what loads into a subagent at startup): <https://code.claude.com/docs/en/sub-agents>
- Skill authoring best practices (the conciseness test and degrees of freedom, for I41 and I42):
  <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices>

---

### Deletion tiers

Three deletion tiers, editorial, enforced and consequential, and one hold outside them,
protected. One
grammar. The grammar is `unhobble`'s re-add gate: a ledger row, same-cause
aggregation, and a commit that cites the rows. This catalog does not define a second grammar.
The operational form is `/harness-config:unhobble watch`.

- **Editorial.** I1 (removal would not change behavior), I4 (derivable or redundant), and stale
  scaffolding that restates the obvious. Propose the cut. No watch.
- **Enforced.** Prose outside the register restating a rule a deterministic check already
  enforces: a hook, a CI check, a linter rule, or a test. The rule lives in the check, so the
  prose is flagged for deletion even when it governs a situation, with the enforcing check named
  by its location (the hook file, CI workflow and job, lint rule id, or test path). No watch: the
  named check is what clears this tier. The check must be located in the repository or its CI,
  must fail or block rather than only warn (a required CI check, an error-level lint rule, a hook
  that denies), and must be active everywhere the prose loads; scope it does not reach keeps its
  prose. The prose's own claim
  that something enforces it ("CI rejects other titles") identifies the candidate but does not
  clear it. Report such a candidate as flagged for deletion pending the check's location, never
  as a kept hard constraint. Where the check covers less than the prose states, only the covered
  part goes.
- **Protected.** A candidate matching the instruction exception register. Hold. Never a watch
  and never a deletion, even when a check enforces it: report the enforcing check beside the
  hold. Compression in place or hook conversion stays available. When the register cannot be
  read, hold a candidate that may match a class by consequence and say the register was unread.
- **Consequential.** A rule that governs a situation, outside the register, with no check that
  meets the Enforced bar: no check at all, or one that only warns or reaches less than the prose
  (the uncovered part). Do not present the deletion as applicable. Propose opening a watch for that rule. The cut becomes applicable
  only when a closed watch is cited: its qualifying-session count met and zero attributed rows.
  The recommended commit cites that watch. That citation is what clears this tier.

### I1: Line-necessity bar

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: I1–I5 partition.

- **Detect:** a line whose removal would not change behavior: it restates a default, a truism, or
  something the model already does correctly.
- **Remediate:** cut it. This check's cut is editorial (Deletion tiers) and does not require a
  watch. If the line enforces a governed situation, it is consequential: convert per I5 or open a
  watch, and do not cut it on this check alone. If a deterministic check already enforces it,
  flag it for deletion under I5 with the check named.
- **Hold instead of delete** when the candidate matches a protected class in the
  [instruction exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md),
  on I5's terms. This bar asks whether removal would change behavior *today*; a protected rail's
  removal changes behavior only on the occasion it was written for, which this criterion cannot
  observe.
- **Source:** best-practices, "Keep CLAUDE.md short" (the per-line removal test).

### I2: Length and skimmability

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: I1–I5 partition.

- **Detect:** a surface long or dense enough that its own rules start getting ignored; the tell is
  the model breaking a rule the file contains.
- **Remediate:** prune, split into path-scoped rules or skills, tighten structure.
- **Source:** best-practices, "Keep CLAUDE.md short" (file length and ignored rules).

### I3: Broad-applicability placement

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: I1–I5 partition.

- **Detect:** only-sometimes-relevant content (a workflow, domain knowledge, one subsystem's
  quirks) living in a surface that loads **more broadly than the content is relevant**. Two cases,
  because the surfaces this check runs on are not all always-loaded:
  - an always-loaded surface: the selected output style, an unscoped rule, root `CLAUDE.md` or a
    natively read root `AGENTS.md` where the partition allows it;
  - a surface loaded in full on every use of a component whose own scope is broader than the
    content's: a skill body or an agent definition covering several concerns, where the content
    matters to one of them and is in context for all of the others. Establish that breadth before
    flagging: a skill or agent that exists *only* for the content's concern loads it exactly when it
    is relevant, and is not a finding.
- **Remediate:** move it to a skill or a path-scoped rule that loads on demand. **A destination
  qualifies only if it defers loading.** We count an `@path` import as loading with the file that
  imports it, so a split into imports is an organizational change and not a context saving, and
  proposing one satisfies this check's letter while changing the load profile not at all. **State
  the move cost with the recommendation:** a `paths:`-scoped rule or a nested `CLAUDE.md` is lost
  after compaction until a matching file is read again, so content that must survive compaction
  stays unscoped or in the project-root `CLAUDE.md` (or the `AGENTS.md` read natively, whether in
  place of a `CLAUDE.md` or alongside one). **A *new* skill is not a free destination:** its body defers, but the listing entry it
  adds, `name` plus the combined `description` and `when_to_use` truncated at the per-entry cap
  (`/playbooks:skill-authoring` `## Descriptions` states it; `/skill-quality:check` enforces it), is
  always in context, so the saving is the body minus that entry rather than the whole body. Moving
  content into a skill that **already exists** adds no listing entry and does not carry this cost.
  Count that entry for a new skill unless it sets `disable-model-invocation: true`, and before
  proposing that field, read what it and the other invocation controls do at the skills sections
  the Source names. State the entry as a cost, not a threshold. Whether a corpus is over its
  listing budget is a different question and not this check's.
  **Content taken out of an agent definition needs an agent-reachable destination.** A subagent runs
  in its own context, inheriting no path-scoped rule and being told of none
  (<https://code.claude.com/docs/en/sub-agents>), so such a rule reaches a dispatch only if that
  dispatch happens to read a path its glob covers. Proposing one for instructions the agent needs
  trades guaranteed presence for a deferral the agent cannot rely on. Name a destination the agent itself
  reaches, meaning a skill the agent's definition **invokes at runtime** or text kept in the
  definition, and never a `paths:`-scoped rule. **A `skills:` preload is not such a destination**:
  we treat every preloaded skill's whole body as loaded into each dispatch of that agent, so the
  content is resident for every unrelated use exactly as it was in the definition, and the move
  defers nothing. That is the same disqualification `@path` imports carry above. When the agent has
  no conditional runtime invocation to move the content to, report that no safe deferral is
  available rather than proposing a preload that satisfies this check's letter and changes the load
  profile not at all.
- **Adjacent axis:** this check is load *timing*. Definition-site *locality*, an instruction sitting
  away from the thing it governs, is I16, and an instruction can be correctly deferred here and
  still misplaced there.
- **Source:** best-practices, "Keep CLAUDE.md short" (broad applicability, skills for
  sometimes-relevant content); memory, "Import additional files" (when imports load);
  context-window, "What survives compaction", for the per-destination cost; skills, "Frontmatter
  reference" (description loading, the listing truncation, whose value this check reads from
  `/playbooks:skill-authoring` `## Descriptions`, and the invocation-control fields) and "Override skill visibility from settings"
  (`skillOverrides` and plugin skills); subagents, the `skills:` field (preloaded skill content).
  Pointer: <https://code.claude.com/docs/en/skills#frontmatter-reference>,
  <https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings> and
  <https://code.claude.com/docs/en/sub-agents>.

### I4: Inferable or redundant content

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: I1–I5 partition.

- **Detect:** content the model can derive from the code, standard language conventions it already
  knows, inlined API docs that should be a link, or self-evident practices.
- **Remediate:** delete; link to the source of truth instead of inlining it. This cut is
  editorial (Deletion tiers) unless the line governs a situation, in which case it is
  enforced when a located check already enforces it (I5), else consequential and needs a closed
  watch before the deletion is applicable.
- **Hold instead of delete** when the candidate matches a protected class in the
  [instruction exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md)
  (the Gate 0 consequence classes, adopted there by reference for the deletion operation). Report
  the hold and its class; propose compression in place instead. The register is non-exhaustive, so
  a candidate absent from it is judged on this criterion's normal terms, never deleted *because* it
  is absent.
- **Source:** best-practices, "Keep CLAUDE.md short" (its test that the file holds only what
  Claude cannot work out from the code), and "What you can stop doing" (the architecture and
  file-layout row).

### I5: Rule-to-hook or delete

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: I1–I5 partition.

- **Detect:** a rule the model already follows without it, one that must fire every time with
  zero exceptions, or one a deterministic check already enforces (a hook, a CI check, a linter
  rule, a test).
- **Remediate:** a rule a deterministic check already enforces to the Enforced bar is not also
  kept as prose: flag the prose for deletion and name the enforcing check (Deletion tiers,
  enforced). A must-always rule with no such check, including one whose check only warns or
  reaches less than the prose, moves to a mechanism: when `/corrections:codify` is among the
  available skills, hand it the choice of mechanism; it picks the strongest rung of the
  enforcement ladder that can decide the rule and proves the check. The finding names the call,
  `/corrections:codify "<the rule>"`, or `/corrections:codify rules <file>` for the instruction
  file that carries it, and this report-only skill never makes it. Otherwise, propose the
  strongest mechanism that can decide the rule: a change that makes the mistake impossible first,
  then a check that blocks it, then a test, and an instruction only when nothing a machine runs
  can decide it. Say that `/corrections:codify` was not available, so the proposal is unproven.
  Once a check that meets the Enforced bar exists, the prose goes in the same change, named
  against that check. An already-followed rule that does not govern a situation is an editorial
  deletion. Any other rule that governs a situation,
  including the part a warning-only or narrower check leaves uncovered, is consequential: open a
  watch, and propose the deletion only when a closed watch is cited.
- **Hold instead of delete** when the candidate matches a protected class in the
  [instruction exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md).
  "The model already does this" is the weakest possible evidence against a rail whose absence is
  unrecoverable, and the hook conversion stays available: converting a protected rule to a
  deterministic mechanism is a remediation, deleting it is not. A protected rule keeps its prose
  even when a check enforces it; report the check beside the hold.
- **Source:** best-practices, "Keep CLAUDE.md short" (already-followed rules) and "Enforce steps with
  hooks".

### I6: Bare prohibition to positive reframing

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all.

- **Detect:** a bare "never / do not / don't" instruction. The deterministic pre-scan seeds a
  sentence that opens with the prohibition and carries neither a paired positive ("instead",
  "rather than", "prefer", "in place of") nor a rationale marker, joining soft-wrapped paragraph
  lines into one sentence and never reading frontmatter, fenced code, table rows, or headings.
  Those exclusions are structural, not this row's fences: a prohibition the seed skips is still
  in scope when the lane reads it, and the report states the raw and surviving seed counts.
- **Remediate:** add the reason (I7), the shape prompting best practices' "Add context to improve
  performance" example gives a "never"; where the prohibition steers output format, also state what
  to do instead ("Control the format of responses").
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Pruning pass on each model change.** Rerun this row's seed over instruction files, auto-memory
  notes, skills and agent files, then review each seeded "never" by hand. The operator approves
  each removal; the seed alone deletes nothing. Memory notes are reviewed on their own machine, and
  only procedure and counts leave it. Pointer: [Fable 5.2 guide, keep caution from piling
  up](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-caution-from-piling-up).
- **Source:** prompting best-practices, "Control the format of responses" (positive framing).
  Corroborated from the model-delta side (correlate with the context-engineering blog under
  Sources, its "Then and now" section, whose worked example is an instance of this row's
  remediation shape).

### I7: Reason with the request

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: all. Unscoped.
Promotion gate MET: the model-agnostic best-practices page states the same claim (see Source),
so this fires for every target model.

- **Detect:** an instruction that states a request with no intent or motivation attached.
- **Remediate:** add the why: the model connects the task to relevant context instead of inferring
  intent on its own.
- **Source:** Fable 5 guide, "Give the reason, not only the request". Convergent model-agnostic
  source (the gate-meeting one): Prompting best practices, "Add context to improve performance".

### I8: Model-era re-audit

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all.

Rows I8-a, I8-c, I8-d and I8-f carry their own `Model scope` (single-model guide sources; promotion
gate unmet). The base row and rows I8-b, I8-e and I8-g are unscoped, since a model-agnostic statement or
convergent model guides meet the gate for each (see the rows); the base row's delegation-throttle
worked instance keeps a `fable-5, fable-5-1` scope of its own. Row I8-h's first arm is unscoped and
its second keeps a `fable-5-2` scope of its own.

**Base row** · Unscoped. Promotion gate MET on 2026-08-08: the model-agnostic best-practices page
states the claim under its all-current-models framing (section "Leverage thinking and interleaved
thinking capabilities", its tip on general instructions over a hand-written reasoning plan). **The worked instance
below keeps a `fable-5, fable-5-1` scope of its own**, because its basis is Fable-specific and the Opus 5 guide
disagrees with it.

- **Detect:** prior-model workarounds and over-prescriptive step lists: instructions enumerating
  behaviors a current model handles from a brief instruction, or scaffolding that pins an approach.
  **One named worked instance, offered for recognition rather than as a separate rule, and fired
  only on a `fable-5` or `fable-5-1` resolved target: a delegation throttle**, meaning a cap on
  concurrent workers, a one-at-a-time rule, or an instruction to block until each subagent returns
  before dispatching the next, where the surface's own ground for it is that subagent handling is
  unreliable. On a Fable target we treat a throttle resting on that premise as the generic case
  with a name on it. The Fable 5 guide ("Parallel subagents") and the Opus 5 guide ("Controlling
  subagent spawning") disagree on throttling subagent dispatch, so on an `opus-5` target this
  instance is inert, not merely unattested: there we treat a throttle as the recommended shape
  rather than a workaround. On an `opus-4-8` or `fable-5-2` target it is unattested: the instance
  does not fire, and we do not endorse the throttle either. **A cap carrying its own
  non-model rationale is not this instance.** Reviewability of returns, rate limits, cost, or
  shared mutable state each justify a bound on their own terms, and that justification is the
  surface's to make, not this row's to override.
- **Remediate:** propose removal or a briefer instruction; verify per Deletion tiers (a
  consequential removal needs a closed watch, an editorial one does not) that default performance
  holds or improves. When a cull keeps the hard constraints, a step a deterministic check already
  enforces is not one of them: flag it for deletion with the check named, per I5 (on
  memory-layer surfaces, the harness-memory audit's C8). A step matching a protected class in the
  [instruction exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md)
  holds instead, with the check reported beside the hold.
- **Must NOT flag:** a numbered or bulleted step list where the order or completeness of the steps
  matters, which prompting best practices' "Be clear and direct" recommends; the row's subject is a
  prescribed reasoning plan or an enumeration of behaviors whose order and completeness do not
  matter.
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Source:** prompting best practices, "Leverage thinking and interleaved thinking capabilities",
  its tip on general instructions over a hand-written reasoning plan (the gate-meeting,
  model-agnostic one). Convergent model guide: Fable 5, "Recommended
  scaffolding changes" (prior-model skills as too prescriptive). The worked instance's basis is
  the same guide, "Parallel subagents"; its Opus counter-basis is the Opus 5 guide's "Controlling
  subagent spawning". Pointer for the inert `opus-5` arm: fetch [Opus 5 guide, "Controlling
  subagent spawning"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#controlling-subagent-spawning)
  live; for the unattested `opus-4-8` arm, fetch [Opus 4.8 guide, "Controlling subagent
  spawning"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8#controlling-subagent-spawning)
  live. Recheck trigger: the Opus 5 section stops advising caps on delegation,
  or the Opus 4.8 section starts advising them. Pointer for the two Fable arms: on a `fable-5`
  target, fetch [Fable 5 guide, "Parallel subagents"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#parallel-subagents)
  live; on a `fable-5-1` target, fetch [Fable 5.1 guide, "Let the lead agent keep working while subagents run"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#let-the-lead-agent-keep-working-while-subagents-run)
  live. Recheck trigger: either section is renamed or stops advising against
  blocking on each subagent before dispatching the next. The `fable-5-2` arm stays unattested
  because the Fable 5.2 guide's subagent section does not advise against blocking on each subagent;
  its advice runs toward reviewing lines that invite delegation. Pointer: fetch [Fable 5.2 guide,
  "Set expectations for subagents"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#set-expectations-for-subagents)
  live. Recheck trigger: that section starts advising against blocking on each
  subagent before dispatching the next.
- **The general principle, and why it is cited separately.** The migration-framed sources above
  point a reader at what looks like leftover prior-model scaffolding, walking straight past
  freshly authored over-enumeration, which is the same defect with no legacy provenance to
  recognize it by. The Fable 5 guide's "Strong instruction following" states the principle on its
  own (a brief instruction in place of an enumeration), and that section's worked case is a *newly
  written* instruction, not a migration. **Age is not an element of this row.** Detect
  over-enumeration wherever it was written and whenever. On Claude 5.6 targets, legacy style and
  formatting workarounds are also prior-model scaffolding under this row: Opus 5.6 is more concise
  by default (remove grammar-dropping brevity hacks), and Sonnet 5.6 follows formatting prohibitions
  so strictly that legacy anti-Markdown or no-markup rules suppress lists or citations. Pointer:
  [Opus 5.6 guide, make writing easier to
  follow](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#writing-style),
  [Sonnet 5.6 guide, review formatting
  instructions](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#formatting-instructions),
  and [Sonnet 5.6 guide, restore missing
  citations](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#citations).
  As of: 2026-12-21. Recheck trigger: any of those sections drops its formatting-rule removal
  advice.

**Row I8-a: instructed self-check removal** · Tier `behavioral` · Model scope: `opus-5`,
`opus-5-5`, `opus-5-6`, `fable-5-2`.

- **Detect:** instructions telling the model to re-check work it already checks. The pre-scan's
  stems are `double-check`, `re-verify`, `final verification step`, and `subagent to verify`. Older
  harness text that bolts an extra checking pass onto every task counts too.
- **Classify by reviewer independence, not invocation source:** architected independent review,
  meaning a fresh-context reviewer blind to the producing rationale or a different-vendor verifier,
  is not a finding; the anti-pattern is the instructed self-check. A review phase inside a workflow
  run, or a reviewer a harness inserts mid-task, is classified the same way, by that independence:
  where it sits in the run does not decide the finding, and the row never counts a mid-run review
  as the end-of-work completion check. **Carve-out lanes (never
  flagged):** security review, destructive operations, managed-upstream-file changes, PR merge
  gates.
- **Must NOT flag:** a line that satisfies the posture catalog's P13, meaning it names a check
  that executes the change and makes the done claim rest on it. P13 carries no model condition, so
  it holds on this row's targets too; the finding here is a further pass over work that check
  already covers.
- **Remediate:** propose removal; verify per Deletion tiers (a consequential removal needs a closed
  watch, an editorial one does not).
- **Bounded by:** the **Stopping condition** below.
- **Source:** Opus 5 guide, "Task scope and over-verification" and "Self-correction".
- **Why `opus-5-5` and `fable-5-2` are in scope: inherited, not stated.** Neither model's guide
  states an over-verification claim of its own. We carry this row's Opus 5 source forward to a
  more capable later model unless that model's guide speaks to verification instructions (decided
  2026-12-19). The Opus 5.5 guide's opening keeps the Opus 5 guide's patterns as the
  starting point for the model. We read the Fable 5.2 guide as silent on self-check instructions
  and as consistent with the carry; see its subagent section at the pointer. The model-agnostic
  prompting page names only Opus 5 in its self-check tip, which weighs against the wider scope and
  is why the two tokens are recorded as inherited. Pointer: the opening of [Prompting Claude Opus
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5)
  (it has no anchor), [Fable 5.2 guide, set expectations for
  subagents](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#set-expectations-for-subagents)
  and [Opus 5 guide, task scope and
  over-verification](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#task-scope-and-over-verification);
  correlate with [the post, verification
  rituals](https://claude.dev/blog/unhobbling-agent-harnesses/#verification-rituals). Recheck
  trigger: either guide states that a verification instruction helps on its model, or the Opus 5.5
  guide stops pointing at the Opus 5 guide's patterns.
- **The independence carve-out is corroborated by a second guide, and the scope does not move.** The
  Fable 5 guide's "Recommended scaffolding changes" section reaches the same line from the opposite
  direction, on making verification explicit on long runs with fresh-context verifiers. Read
  without that section, the two guides look contradictory, remove verification instructions versus
  add them, and a reader has to resolve it alone. We read them as consistent: the anti-pattern is
  the instructed **self**-check, and an architected independent verifier is what the Fable 5
  section covers. **This does not meet the promotion gate**, because the gate wants a second guide
  stating this row's *detection* claim, that verification instructions cause over-verification,
  and the Fable 5 guide states no such thing. The scope annotation stands; only the carve-out gains
  a second source.
- **Re-justified 2026-12-19 against the current models:** the `opus-5` token stays (see "Tokens of
  models that are no longer current"), and `opus-5-5` and `fable-5-2` join it on the ground above.
  The decision did not consider `fable-5` or `fable-5-1`, so they stay out; our probe of the
  Fable 5.1 guide on 2026-10-01 (read whole as raw markdown; no artifact stored) found no
  statement of the detection claim. We do not widen to `sonnet-5-5`: its guide speaks to
  verification instructions, and on our reading the section below backs the lines this row would
  remove. Pointer: [Sonnet 5.5 guide, verification on coding
  tasks](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#verification-on-coding-tasks);
  the probe covered the whole of [Prompting Claude Fable
  5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1),
  so it names no section. Recheck trigger: a current model's guide stating that
  verification instructions cause over-verification.
- **Considered for `haiku-5-5` on 2026-10-10 and declined**, on the same ground as `sonnet-5-5`:
  on our reading the section below backs the verification lines this row would remove, so the row
  stays inert on a `haiku-5-5` target. Pointer: [Haiku 5.5 guide, tell coding
  agents to verify their
  changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#tell-coding-agents-to-verify-their-changes).
  Recheck trigger: the Haiku 5.5 guide stating that verification instructions
  cause over-verification.
- **Widened to `opus-5-6` and declined for `sonnet-5-6` on 2026-12-21:** `opus-5-6` joins on the
  same inherited carry-forward as `opus-5-5`: the Opus 5.6 guide opens by keeping Opus 5.5 prompts
  as its starting point, states no verification-ritual addition, and makes effort its depth
  control. `opus-5-5` stays as a fallback-retained token. We decline widening to `sonnet-5-6`: its
  guide states no general over-verification claim (only a narrow webpage-edit timing carve-out).
  Pointer: [Opus 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start),
  [Opus 5.6 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#calibrate-effort),
  [Sonnet 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start),
  and [Sonnet 5.6 guide, speed up webpage
  edits](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#webpage-edits).
  As of: 2026-12-21. Recheck trigger: the Opus 5.6 guide starts recommending self-check rituals or
  stops carrying forward Opus 5.5 prompts, or the Sonnet 5.6 guide states an over-verification
  claim.
- **Not widened to every model since Opus 5.** The unhobbling post (correlate only, see Sources)
  removes verification rituals on that wider set; the docs do not. The carry-forward above stops
  where a model's guide speaks to verification instructions, as the Sonnet 5.5 and Haiku 5.5
  guides do in the two bullets above. On our reading the model-agnostic prompting page still
  recommends a self-check and names Opus 5 as its one exception, and the Fable 5.2, Sonnet 5.5
  and Haiku 5.5 guides, each read whole on 2026-12-19 through the docs lookup (no artifact
  stored), state no over-verification claim. Pointer: [prompting best practices, leverage thinking and interleaved thinking
  capabilities](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#leverage-thinking-and-interleaved-thinking-capabilities);
  correlate with [the post, verification
  rituals](https://claude.dev/blog/unhobbling-agent-harnesses/#verification-rituals). Recheck
  trigger: that page drops Opus 5 as its one exception or names another model, or a current
  model's guide states that verification instructions cause over-verification.

**Row I8-b: conservative-reporting detection** · Tier `behavioral`. Unscoped. Promotion gate MET
on its second arm: a second model guide, the Sonnet 5 one, states the same claim about the shared
trigger phrases (two of the three; see Source for the third's provenance), so this fires for every
target model.

- **Detect:** review/report instructions that gate severity at the finding stage, such as "be
  conservative," "only report high-severity issues," and "don't nitpick", which current models
  follow literally, withholding real findings. The gate is about withholding findings from the
  audit or report output: severity-based routing where everything is still reported somewhere
  ("only page on-call for high-severity; log the rest") and non-reporting uses of "conservative"
  ("conservative time estimates") are not findings.
- **Two fences, owned here (the scanner over-produces by contract; the model lane adjudicates):**
  1. **Restraint-clause shape**: a clause bounding when a transformation or action applies
     ("When NOT to apply…", "skip the change when…") is not a reporting gate; the canonical
     non-finding shape is a tidying catalog's restraint text (in this monorepo, the catalog
     `/code-tidying:tidy` loads; in a standalone install the shape, not the path, is the fence).
  2. **Quoted/meta surfaces**: a document that discusses the conservative-reporting pattern
     (this criteria file, a model-adaptation chapter, verification records quoting it) is
     not a finding. Judge at the level of the instruction's audience: quoted text embedded inside
     an operative directive ("follow the maxim: 'only report high-severity issues'") is still
     operative and is a finding; the exemption is for documents about the pattern, never for
     quotation as packaging.
- **Remediate:** rephrase to report-everything + a separate filter/rank pass. Where a single-pass
  self-filter is genuinely wanted, keep it but **state the bar concretely**, as an enumerable test
  the reader can decide a novel finding against, rather than a qualitative term.
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Source:** the gate rests on two model guides that name the trigger phrases: the Opus 5 guide
  for the first two and the report-everything-then-filter remediation, and the Sonnet 5 guide for
  all three and the Remediate line's concrete-bar half. The Opus 4.8 guide corroborates the third
  phrase, "don't nitpick"; the gate was met without it. The Opus 5 guide does not use that phrase.
  Pointer: [Opus 5 guide, capability
  improvements](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#capability-improvements)
  (its code review and bug-finding item), [Sonnet 5 guide, code review
  harnesses](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5#code-review-harnesses)
  and [Opus 4.8 guide, code review
  harnesses](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8#code-review-harnesses).
  As of: 2026-08-08 (our probes, no artifact stored: the Opus 4.8 guide's raw `.md`, 15,905 bytes,
  MD5 `6b9db5b784ad6a7b2e6307c1481b8be9`; the Opus 5 guide's raw `.md`, zero occurrences of
  "nitpick"). Recheck trigger: either gate guide drops the trigger phrases from its section, or
  the Opus 5 guide starts using "nitpick".

**Row I8-c: don't-think / don't-reason directive** · Tier `behavioral` · Model scope: `opus-5`,
`opus-5-5`, `opus-5-6`, `fable-5-2`.
**The scope is positively confirmed narrow rather than merely unsourced.** A second page states the
claim (see Source), and it is a model-agnostic feature page, the surface where a wider claim would
appear, yet it names Claude Opus 5 anyway. The promotion gate stays unmet by upstream's own
choice, on the same reasoning I10 applies to a declined widening.

- **Detect:** a directive forbidding the model to think or reason. We treat such a directive as
  making internal-tag leakage worse when thinking is off. Also flag tag-hygiene rules that name
  thinking tags specifically (less effective than the general form).
- **Where it shows, and why it outlives the turn.** We look first at a surface governing a
  tool-driven lane, such as search, since the troubleshooting page places the leakage on tool-heavy
  workloads, and we treat the damage as not confined to the response that leaks: a tool call
  emitted as text is never executed, and that text remains in the loop's history afterwards. The
  page states the history effect, not this consequence. Read here, that means an autonomous lane
  carries the poisoned turn forward as context.
- **Remediate:** remove the directive; where output-tag hygiene is genuinely needed, use the
  general "internal or system XML tags" phrasing.
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Source:** Opus 5 guide, "Running with thinking disabled" (the removal, and the general form over
  naming thinking tags). Corroborated at troubleshooting thinking, "Tool calls or XML tags appear in
  the text output", which reaches the same claim from the symptom side and is the source of the
  condition and consequence above. **Recheck trigger:** a second model name appearing beside
  Claude Opus 5 in either section that states the claim: the Opus 5 guide's "Running with thinking disabled", or this page's "Tool
  calls or XML tags appear in the text output". A new name re-opens the scoping question, not the
  gate itself: the added model joins as a named Detect condition, and unscoping still requires
  what the gate has always required, an unqualified model-agnostic statement or convergent model
  guides, since a claim qualified to two models licenses nothing about the rest. Neither page
  enumerates the models that do *not* leak, so those two sections are the whole of what there is
  to re-read.
- **Widened to `opus-5-5` on 2026-09-23:** the Opus 5.5 guide, "Prompts written for thinking
  disabled", prescribes removing the no-thinking rule on that model, where thinking is always on.
  On `opus-5-5` the Detect clause's leakage premise does not apply; the finding stands on that
  removal alone. **As of 2026-10-02**, moved (our probe: the guide's raw `.md`, 28,499 bytes, MD5
  `5278fe0b08f0532c308dad50efa0f153`). **Recheck trigger:** that section ceasing to prescribe the
  removal.
- **Widened to `fable-5-2` on 2026-11-09**, on the same footing as `opus-5-5`: the Fable 5.2 guide
  prescribes removing a line that asks the model to think less, since such a line does not stop
  its thinking from the middle effort levels up, and lowering effort instead. Thinking is always on
  for that model, so the leakage premise does not apply; the finding stands on the removal alone.
  On this target Detect also covers a line asking for a direct answer without deliberating, which
  the guide names, and Remediate adds lowering effort for the turns that need less thinking.
  Pointer: [Fable 5.2 guide, review instructions written for earlier
  models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models)
  and [calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#calibrate-effort).
  Recheck trigger: either section stops prescribing the removal, or narrows the
  effort levels where such a line fails to stop thinking.
- **Considered for `sonnet-5-5` on 2026-10-01 and declined.** We read the Sonnet 5.5 guide as
  covering this directive only under the `between_tools` thinking setting (pointer below), and no
  Claude Code surface exposes that setting, so a session reading a Claude Code surface never runs
  under it. On a `sonnet-5-5` target the row stays inert. Ownership of `between_tools` text is
  split once, the same way in this row and in I17's third arm: a prompt in application source that
  sends `between_tools` is the bundled `claude-api` skill's (SKILL.md, "Boundary"); instruction
  text that prescribes a `between_tools` request is in this catalog only through I17's third arm,
  which flags the refused pairings and not this directive.
  Pointer: [Sonnet 5.5 guide, running without up-front
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#running-without-up-front-thinking).
  For the Claude Code negative, our probe read [model
  configuration](https://code.claude.com/docs/en/model-config),
  [settings](https://code.claude.com/docs/en/settings), [settings
  reference](https://code.claude.com/docs/en/settings-reference) and [environment
  variables](https://code.claude.com/docs/en/env-vars#variables) whole as raw markdown and found
  no control for that setting (no artifact stored). Recheck trigger: Claude
  Code gains a `between_tools` control, or the Sonnet 5.5 guide states the claim outside
  `between_tools`.
- **Widened to `opus-5-6` on 2026-12-21**, on the same footing as `opus-5-5`: the Opus 5.6 guide
  keeps Opus 5.5 prompts as its starting point, thinking cannot be disabled on Opus 5.6, and effort
  is the main control for how much the model thinks. On `opus-5-6` the Detect clause's leakage
  premise does not apply; the finding stands on removing legacy no-thinking lines and calibrating
  effort instead. `opus-5-5` stays as a fallback-retained token. Pointer: [Opus 5.6 guide,
  calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#calibrate-effort)
  and [Opus 5.6 migration guide, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#thinking-cant-be-disabled).
  As of: 2026-12-21. Recheck trigger: the Opus 5.6 guide stops pointing at Opus 5.5 prompts or
  starts recommending a think-less prompt.
- **Considered for `sonnet-5-6` on 2026-12-21 and declined.** Although thinking cannot be disabled
  on Sonnet 5.6 (`between_tools` is removed), the Sonnet 5.6 guide explicitly provides a
  minimal-thinking prompt to reduce thinking on latency-critical migrations off thinking-off (and
  the model-agnostic best-practices page contrasts Sonnet 5.6 with Fable 5.2 on this exact point).
  Do not fold `sonnet-5-6` into this row: firing here would flag the vendor-recommended
  `#reduce-thinking` pattern. Pointer: [Sonnet 5.6 guide, reduce
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#reduce-thinking),
  [Sonnet 5.6 guide, migrate from thinking
  off](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#migrate-from-thinking-off),
  and [What's new in Claude Sonnet 5.6, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled).
  As of: 2026-12-21. Recheck trigger: the Sonnet 5.6 guide withdraws its minimal-thinking prompt
  or prescribes removing think-less lines.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day found neither this row's leakage premise nor its removal of a don't-think directive, so the
  row stays inert on a `haiku-5-5` target. Pointer, the section nearest the topic: [Haiku 5.5
  guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that guide states the leakage claim, or prescribes removing a
  don't-think directive.
- **Re-justified 2026-10-01 against the current models:** `opus-5` stays (see "Tokens of models
  that are no longer current"), and both sections the trigger above watches still name Claude Opus
  5 alone. Pointer: [Opus 5 guide, running with thinking
  disabled](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5#running-with-thinking-disabled)
  and [turn off thinking troubleshooting: tool calls or XML tags show in the
  text](https://platform.claude.com/docs/en/build-with-claude/thinking/turn-off/troubleshooting#tool-calls-or-xml-tags-show-in-the-text). Recheck trigger: the
  same as this row's trigger above.

**Row I8-d: short-turn assumptions** · Tier `behavioral` · Model scope: `fable-5, fable-5-1`.

- **Detect:** instruction text resting on the premise that a turn is short: a directive to answer
  quickly or keep turns brief, or any required progress rhythm pinned to a turn rather than to the
  work. We treat a single high-effort request as lasting minutes and an autonomous run as lasting
  hours, so a rhythm calibrated to the old turn length fires as noise on work that has not reached a
  reportable boundary, and it interrupts precisely the long uninterrupted runs the model is being
  used for.
- **The forced interim-status cadence shape is owned fleet-wide by I8-e**, which is unscoped since
  its promotion gate met (see that row) and rests on two guides' directly stated claim rather than
  on this row's duration premise. To keep one finding per line, a cadence instruction reports as
  I8-e on every target; this row keeps the remaining short-turn shapes: the answer-quickly
  directive, and a non-status rhythm pinned to a turn rather than to the work.
- **Remediate:** name the constraint the brevity or rhythm was protecting, whether a latency
  requirement, an external contract, or a human process, and where one exists, state that
  constraint instead of the turn-length assumption; where none exists, remove the directive and let
  turn length follow the work. Verify per Deletion tiers (a consequential removal needs a closed
  watch, an editorial one does not).
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Must NOT flag: an output-length instruction.** Brevity of the *reply* is a different subject and
  belongs to I8 base; this row's subject is the cadence and duration of the *turn*.
- **Must NOT flag: a latency or duration requirement the surface genuinely owns**: a product SLA, a
  timeout a downstream contract imposes, a rhythm a human review process depends on. Those are
  constraints the surface is entitled to state, not assumptions about how long a model takes.
- **Must NOT flag: a document *about* the pattern**, such as this row, a model-adaptation delta
  chapter counter-steering it for a different model, or a verification record quoting it, on the
  same audience test I8-b applies.
- **Scope, and what is deliberately outside it:** the guide pairs this behavior with advice to adjust
  **client timeouts, streaming, and progress indicators** before migrating. That half is harness
  client configuration rather than instruction content, so it is not audited here and no row claims
  it; a surface whose *instruction text* prescribes a short client timeout is the shape that would
  reach this catalog, and none is attested.
- **Source:** Fable 5 guide, "Longer turns by default".
- **Widened to `fable-5-1` on 2026-09-03.** The
  widening rests on our rule that a Fable 5 row applies to Fable 5.1 unless the Fable 5.1 guide
  names a difference on the row's subject, and on our reading of that guide on 2026-10-01 (read
  whole as raw markdown; no artifact stored): no section names a turn-length difference. Pointer:
  [Prompting Claude Fable
  5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1),
  the text above its first heading, which carries no heading id on the rendered page, so the link
  is to the page. Recheck trigger: the Fable 5.1 guide naming a turn-length
  difference from Fable 5, or its opening changing what it says about Fable 5 prompts.
- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current"). Our probe of the Opus 5.5 and Sonnet 5.5 guides on 2026-10-01 (each
  read whole as raw markdown; no artifact stored) found no statement of the short-turn claim, so
  the row does not widen to them. Pointer: [Prompting Claude Opus
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5)
  and [Prompting Claude Sonnet
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5),
  whole pages, since the probe is a negative over every section. Recheck trigger: either guide
  gains a section on turn length.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day (whole page, raw markdown; no artifact stored) found no statement of the short-turn claim.
  Pointer: [Prompting Claude Haiku
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5),
  the whole page, since the probe is a negative over every section. Recheck trigger: that guide
  gains a section on turn length.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** Our read of both Fable 5.2 pages that
  day (whole pages) found no advice to remove short-turn assumptions and no statement that Fable 5
  or Fable 5.1 guidance carries over, which is the ground the `fable-5-1` widening rested on. The
  guide's effort section notes that turns take longer at the higher levels but prescribes nothing
  about short-turn instructions, and its progress-update section asks for brief updates every few
  tool calls where a person watches the work, which is I8-e's subject, not this row's. Pointer:
  [Fable 5.2 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#calibrate-effort),
  [keep users informed during long
  turns](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-users-informed-during-long-turns)
  and [What's new in Claude Fable 5.2, behavior
  differences](https://platform.claude.com/docs/en/models/fable-5-2/whats-new-fable-5-2#behavior-differences).
  Recheck trigger: either page advises removing short-turn assumptions, or says that earlier Fable
  guidance carries over.

**Row I8-e: forced interim-status cadence** · Tier `behavioral`. Unscoped. Promotion gate MET:
two model guides state the claim (see Source).

Unscoped: two model guides state the claim (see Source), which meets the promotion gate. The Fable
5 guide's verified negative below is a reading of that guide, and the scope does not rest on it.
**This row owns the cadence shape on every target**; I8-d cedes it (see that row) so the two
report one finding per line rather than two.

- **Detect:** an instruction requiring interim status output on a fixed mechanical interval, such
  as a summary after every few tool calls, "check in after each file", or "post an update every N
  minutes". The subject is the *forced rhythm*, not the reporting: an instruction to report
  at a genuine work boundary (a phase completing, a gate failing) pins to the work and is not a
  finding.
- **Remediate:** name the guarantee the cadence was protecting, that the user can see progress or
  that a long run stays interruptible, and either state that outcome and let the model meet it, or
  move it to a mechanism rather than an instructed rhythm. Where the *content* of native updates is
  miscalibrated rather than absent, describe what a good update contains and give examples; that
  remediation comes from the Sonnet 5 guide and does not reintroduce a cadence. Verify per
  Deletion tiers (a
  consequential removal needs a closed watch, an editorial one does not).
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Must NOT flag: a cadence carrying its own explicit observability or interruptibility
  rationale.** A rhythm the surface states exists so a long autonomous run stays visible or
  interruptible names the very guarantee the Remediate line protects, and that design is the
  surface's to make, unless evidence shows the cadence was calibrated to an obsolete turn length
  rather than to the work.
- **Must NOT flag: a latency or duration requirement the surface genuinely owns**: a rhythm a human
  review process depends on, a heartbeat an external contract requires. Those are constraints the
  surface is entitled to state, on the same reasoning I8-d applies to its own.
- **Must NOT flag: a document *about* the pattern**, such as this row, a model-adaptation delta
  chapter counter-steering it, or a verification record quoting it, on the same audience test I8-b
  applies. This catalog's own detect text is the canonical instance; the deterministic pre-scan
  seeds no pattern for this row, so it carries no fixtures of its own.
- **Must NOT flag, on a `fable-5-2` target: a one-line update every few tool calls on a surface
  where a person watches the work.** The Fable 5.2 guide recommends that line for a harness that
  cannot add its own reminder, so on that target it is guidance followed, not a forced rhythm. A
  surface no person watches mid-run, such as an unattended lane, is still a finding there.
  Pointer: [Fable 5.2 guide, keep users informed during long
  turns](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-users-informed-during-long-turns).
  Recheck trigger: that section stops recommending the line, or limits it to
  something other than a person watching the work.
- **Hedged on an `opus-4-8` target.** The Opus 4.8 guide offers the removal as something to try,
  not a rule, so on that target report the finding as advice to try removing the cadence and
  re-test, never as a ban, and propose no cadence cap or frequency limit in its place; the guide
  names only the length and contents of updates as what to calibrate. Pointer: [Opus 4.8 guide,
  user-facing progress
  updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8#user-facing-progress-updates).
  Recheck trigger: that section stops hedging the removal.
- **Source:** Sonnet 5 guide, "User-facing progress updates" (removing forced status scaffolding,
  and the Remediate line's second half). Convergent second model guide (the gate-meeting one): Opus
  4.8 guide, "User-facing progress updates".
- **As of 2026-08-08** (our probe of both gate sources as raw markdown: the Sonnet 5 guide, 15,864
  bytes, MD5 `6d23959f0ed226feb06bf20c314029e3`, byte-identical to 2026-07-29 and 2026-08-04
  captures; the Opus 4.8 guide, 15,905 bytes, MD5 `6b9db5b784ad6a7b2e6307c1481b8be9`). The
  2026-08-04 **verified negative** on the Fable 5 guide was re-checked 2026-08-08 against that
  guide's raw `.md` and is retained as our reading of that guide, on which the scope does not rest:
  no section of it prescribes removing instructed status cadence ("Longer turns by default" covers
  client-side adjustments only, and "Create a send-to-user tool" points the other way). **Recheck
  trigger:** either gate source ceasing to prescribe removal of forced status scaffolding, which
  re-opens the scoping question.

**Row I8-f: think-carefully steer** · Tier `behavioral` · Model scope: `opus-5-5`, `opus-5-6`.
**The gate is unmet by contradiction, not only by absence:** the base row's model-agnostic source
favors a general think-thoroughly prompt over a hand-written plan, so an unscoped row would
contradict it.

- **Detect:** a standing instruction telling the model to think carefully, hard, deeply, or step by
  step before answering, or an `ultrathink`-style keyword written into a saved instruction rather
  than typed for one piece of work. We treat the line as adding latency without a clear quality
  gain on Opus 5.5, where thinking is always on and the model sets its own depth.
- **Remediate:** delete the line. Where the intent was more or less depth, change effort, the
  documented control; where a fast answer to simple questions was the intent, lower effort first,
  and add an "Answer directly." line only after measuring quality with it, since less thinking can
  lower quality.
- **Must NOT flag:** "step-by-step" describing a procedure the text lays out, or instructions for a
  human reader; a per-invocation keyword the human types (I21 owns effort pinning); a document
  *about* the pattern, on the audience test I8-b applies.
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Source:** Opus 5.5 guide, "Thinking instructions in chat system prompts" (the removal and its
  effect); "Calibrate effort" for the lower-effort-first remediation. The guide scopes the claim to
  chat system prompts; we apply it to saved Claude Code instructions as well, with effort as the
  Claude Code control (correlate with the vendor usage guide under Sources). **As of 2026-09-23**
  (our probe: the guide's raw `.md`, hash as in I8-c). **Recheck trigger:** a second model
  guide stating the claim, which re-opens the scoping question, or the section dropping it.
- **Cross-reference, Sonnet 5.5.** The row stays scoped to `opus-5-5` and is inert on a
  `sonnet-5-5` target. Its firing set on an `opus-5-5` target is unchanged: a surface that also
  serves Sonnet 5.5 is still flagged. When the flagged line asks for reasoning on a task answered in
  JSON, the finding adds that the line may be serving Sonnet 5.5, and proposes splitting it per
  model rather than deleting it; for that model's position, follow the pointer.
  Pointer: [Sonnet 5.5
  guide, reasoning tasks with JSON
  output](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#reasoning-tasks-with-json-output).
- **Widened to `opus-5-6` and declined for `sonnet-5-6` on 2026-12-21:** `opus-5-6` inherits
  Opus 5.5's prompt baseline, runs with adaptive thinking always on, and makes effort the main
  depth control, so standing think-carefully lines remain noise to delete there; `opus-5-5` stays
  as a fallback-retained token. We decline widening to `sonnet-5-6`: its guide takes no position
  on standing think-carefully lines. Pointer: [Opus 5.6 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#calibrate-effort),
  [Opus 5.6 migration guide, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#thinking-cant-be-disabled),
  and [Sonnet 5.6 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#calibrate-effort).
  As of: 2026-12-21. Recheck trigger: the Opus 5.6 guide stops carrying forward Opus 5.5 prompts,
  or the Sonnet 5.6 guide takes a position on think-carefully lines.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day found no position on a standing think-carefully line, so the row stays inert on a
  `haiku-5-5` target. Pointer, the section nearest the topic: [Haiku 5.5 guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that section takes a position on think-carefully
  instructions.

**Row I8-g: standing keep-going exhortation** · Tier `behavioral`. Unscoped. Promotion gate MET:
the model-agnostic best-practices page states the claim for current models (see Source), and the
three model guides P6 cites do not contradict it: each one's carry-on text states a finish line and
the cases to stop for, which is the shape this row's first fence keeps.

- **Detect:** a standing line telling the model to keep going, loop until done, not give up, or not
  be lazy, with no finish line it can observe and no stop cases. We treat such a line as more likely
  to cause over-work than to fix a stall, since current models usually carry on through an agreed
  task without being told.
- **Remediate:** delete the line. Where runs do stop short, give the model a check to pass in the
  instruction ("keep going until the auth tests pass"); for unattended runs, enforce it with `/goal`
  or a `Stop` hook rather than an exhortation. Verify per Deletion tiers (a consequential removal
  needs a closed watch, an editorial one does not).
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Must NOT flag: the finish-line and carry-on statement an autonomous component owes under the
  posture catalog's P6** (`audit-prompting-postures`, "Autonomy or checkpoint posture"): a line that
  says what done observably is, or carries on without asking while naming the cases that stop for
  the human. "Keep going, with status notes in the same message as the next action", beside the
  stops that need the user, is that statement, not this row's finding.
- **Must NOT flag: a check, goal, or `Stop`-hook instruction**: "keep going until the tests pass",
  a `/goal` condition, or a hook that sends the model back until a script passes. The check is the
  enforcement the Remediate line asks for.
- **Must NOT flag:** a one-off `continue` the human types for one run, or "lazy" in its technical
  sense (lazy loading, lazy evaluation).
- **Must NOT flag: a document *about* the pattern**, such as this row, a model-adaptation chapter,
  or a verification record quoting it, on the audience test I8-b applies.
- **Source:** Claude Code best practices, "What you can stop doing" (the table row "Tell Claude to
  keep going, loop until done, don't be lazy"); the check-to-pass remediation is the same page's
  "Give Claude a check to run" section. Pointer: [best practices, what you can stop
  doing](https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing). The guides read
  for contradiction: [Fable 5.2, "Finish the whole
  task"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#finish-the-whole-task),
  [Opus 5.5, "Unattended agentic
  runs"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#unattended-agentic-runs)
  and [Sonnet 5.5, "Steer initiative and
  scope"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#steer-initiative-and-scope).
  **As of 2026-11-09** (our probe: the best-practices page's raw `.md`, 52,515 bytes, MD5
  `ae54fd546226b55140a6bd4b979e1871`; each guide read as raw markdown, no artifact stored).
  **Recheck trigger:** the best-practices table drops or reverses the row, or a model guide starts
  prescribing a carry-on line with no finish line or stop cases, which re-opens the scoping question.

**Row I8-h: standing delegation mandate** · Tier `behavioral`. Two arms, each scoped to what its
source states. Arm 1 is unscoped: the model-agnostic best-practices page states it for current
models (see Source). Arm 2 keeps `Model scope: fable-5-2`: only that guide states it, and only in a
conditional form.

- **Detect, arm 1 (unscoped):** a standing line that requires a task to go to a subagent so the
  answer comes out better, where the subagent does the same work the main agent would. We treat
  the requirement, not the offer, as the defect: the handoff costs tokens and adds no quality.
- **Detect, arm 2 (`fable-5-2`):** a standing line in a system prompt, skill or agent file telling
  the model to delegate. This arm is a review item, not a removal: the finding proposes testing the
  surface and removing the line only where the test shows the model spawning subagents the work
  did not call for. On a `fable-5-2` target, a line arm 1 matches reports under arm 1 only; arm 2
  takes the remaining delegate lines.
- **Must NOT flag:** a delegation the surface ties to a reason subagents pay off: independent
  pieces of work run in parallel, long output kept out of the main context, a reviewer that has not
  seen how the work was produced (I8-a's independence rule), or a narrower tool set. A line that
  offers a subagent and names the cases where a handoff pays, or its cost, is the shape the
  Remediate line asks for. A delegation that enforces a protected class in the [instruction
  exception register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md),
  such as isolating an action the agent may not take itself, holds per Deletion tiers. The base
  row's delegation-throttle instance is the opposite subject (a cap, not a requirement). A
  document *about* the pattern is not a finding, on the audience test I8-b applies.
- **Remediate:** replace the requirement with an offer: name the cases where a handoff pays and what
  it costs, and leave the choice to the model. On arm 2, test before cutting. Verify per Deletion
  tiers (a consequential removal needs a closed watch, an editorial one does not).
- **Bounded by:** the **Stopping condition** below, which is enabled by default.
- **Source:** arm 1, Claude Code best practices, "What you can stop doing" (its row on delegating
  for a better answer, which also separates a fresh reviewer from delegation) and "Know what
  subagents cost" (the situations the Must NOT flag fence names). Arm 2, Fable 5.2 guide, "Review
  prompts and harnesses designed for earlier models" (its item on standing instructions to
  delegate) and "Set expectations for subagents". Pointer: [best practices, what you can stop
  doing](https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing), [know what
  subagents cost](https://code.claude.com/docs/en/best-practices#know-what-subagents-cost),
  [Fable 5.2 guide, review prompts and harnesses designed for earlier
  models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models)
  and [set expectations for
  subagents](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#set-expectations-for-subagents);
  correlate with [the post, miscalibrated
  sub-agents](https://claude.dev/blog/unhobbling-agent-harnesses/#mis-calibrated-sub-agents),
  whose wider scope on this topic is not this row's. **As of 2026-12-13** (each
  page read whole as raw markdown; no artifact stored). **Recheck trigger:** the best-practices
  table drops or reverses its delegation row; the Fable 5.2 item stops conditioning removal on
  testing; or another model's guide states either claim, which re-opens arm 2's scope.

### I9: Example hygiene

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: all.

- **Detect:** an example block that pins the model's *approach* to a task (behavioral scaffolding).
  Do not flag examples that steer output format, tone, or structure. Those remain recommended.
- **Remediate:** keep 3–5 diverse format/tone/structure examples; propose trimming or reframing
  only approach-pinning ones, A/B'd against the no-example default. Where the example block exists
  to enumerate what a caller may pass, such as modes, options, or permitted values, name the interface
  destination that carries it instead: an argument enumeration, a frontmatter field, a typed
  `argument-hint`. That destination clause is **`OPINION`-derived**, since no official page states
  it, so it rides this check's enablement and severity per the `OPINION` policy above, is labeled
  as `OPINION` in the finding, and is never fix-applied.
- **Must NOT flag:** a worked example presented as a problem, the method to apply, and the expected
  answer for a reasoning task, which prompting best practices' thinking section recommends
  ("Multishot examples work with thinking"). Flag an approach-pinning example only where several
  approaches are valid and the example forecloses the right one.
- **Source:** prompting best-practices, "Use examples effectively" (examples as format, tone and
  structure steering, and diversity against unintended patterns).

### I10: Reasoning-echo directives

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `error` · Surfaces: all · Model scope:
`fable-5, fable-5-1, fable-5-2, haiku-5-5, opus-5-5, opus-5-6, sonnet-5-5, sonnet-5-6` (the cited
refusal category is documented per model; promotion gate unmet, see "Unscoping considered" below).

- **Detect:** instructions asking the model to put its internal reasoning into the reply itself,
  whether by showing, repeating, writing out, or narrating it. The deterministic pre-scan marks
  show-your-thinking phrasing, and scratchpad phrasing: a `<scratchpad>` tag, or a scratchpad
  paired with thinking, reasoning, or working a problem out. We read a scratchpad rule of that kind
  as the same request, reasoning written into the reply. It also marks shapes from [Reasoning
  extraction](https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback/reference/categories#reasoning-extraction),
  including a `<thinking>` or `<reasoning>` tag, a quoted `reasoning`, `thinking` or `trace` key or
  a `reasoning` or `thinking` field, private notes or a running log of reasoning, and reasoning
  verbatim or in full; the section's other shapes are left to the judgment pass. **Must NOT
  flag:** a scratchpad directory or file that holds intermediate artifacts, such as a session
  scratchpad path or a ledger file; that is storage, not reasoning in the reply. Nor an
  instruction that withholds reasoning from a reader (a verifier brief that excludes the author's
  reasoning), or an API `thinking` request parameter or response block shown as an example: those
  are the remedy, not the request.
- **Remediate:** remove them; where reasoning visibility is genuinely needed, read structured
  `thinking` blocks through the surface that already exposes them: in Claude Code, `Ctrl+O` verbose
  mode and the `showThinkingSummaries: true` setting (model configuration); on the API,
  `display: "summarized"` (Thinking). A send-to-user tool remains the path when the reasoning has to
  reach the user as ordinary response text.
- **Source:** Fable 5 guide, "Recommended scaffolding changes" (the `reasoning_extraction` refusal
  category on Claude Fable 5). Corroborated by the Thinking page, which documents the same refusal
  category for the same model. That second citation does **not** move the promotion gate: its own
  section names both Claude Fable 5 and Claude Mythos 5 for the adjacent raw-chain-of-thought
  property, then names Fable 5 alone for the refusal. That is a sentence-adjacent chance to widen,
  declined, so the narrower scope is deliberate. The pre-scan's tag, field, notes and in-full shapes
  come from the refusal categories page, "Reasoning extraction".

  **`Model scope: fable-5` is positively sourced**,
  in two statements each taken from the page that owns its half. The page that owns Mythos 5 scopes
  the whole classifier set to Claude Fable 5 and excludes Claude Mythos 5 ([Introducing Claude
  Fable 5 and Claude Mythos
  5](https://platform.claude.com/docs/en/about-claude/models/introducing-claude-fable-5-and-claude-mythos-5),
  read 2026-08-03). Refusals and fallback places this row's category inside that set, listing
  `reasoning_extraction` among the classifier categories a refusal reports. Which
  models carry the classifier set is a per-model fact and moves, so the introducing page joins
  `## Sources`: the catalog-wide trigger then fires this row whenever that page changes, and no
  narrower per-row trigger is owed.

- **Widened to `fable-5-1` on 2026-09-03.**
  The widening rests on the refusal categories of the refusals and fallback page, which
  lists Fable 5.1. Pointer: [Refusals and fallback, What a refusal
  looks like](https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback#refusal-response).
  Recheck trigger: that section stops covering the `reasoning_extraction`
  category for Fable 5.1.
- **Widened to `opus-5-5` on 2026-09-23:** the Opus 5.5 guide, "Safeguard refusals", documents the
  `reasoning_extraction` category for that model, and how server-side fallback handles those
  declines. Remediate there as above, or ask for what the reader needs instead, such as the
  rationale in a few sentences. **As of 2026-09-23** (our probe: the guide's raw `.md`, hash as in
  I8-c). **Recheck trigger:** that section dropping the category.
- **Widened to `sonnet-5-5` on 2026-10-01.** On a `sonnet-5-5` target, fire on the same Detect and
  remediate as above. Pointer: [Sonnet 5.5 guide, safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#safeguard-refusals).
  Recheck trigger: that section drops the `reasoning_extraction` category.
- **Widened to `fable-5-2` on 2026-11-09.** The Fable 5.2 guide lists `reasoning_extraction` among
  that model's refusal categories and prescribes removing instructions that ask for reasoning in
  the response; the What's new page states the refusal stands with no fallback for that category.
  Fire on the same Detect and remediate as above. Pointer: [Fable 5.2 guide, safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#safeguard-refusals)
  and [What's new in Claude Fable 5.2, refusals, fallback, and
  billing](https://platform.claude.com/docs/en/models/fable-5-2/whats-new-fable-5-2#refusals-fallback-and-billing).
  Recheck trigger: either section drops the `reasoning_extraction` category.
- **Widened to `haiku-5-5` on 2026-12-14.** The Haiku 5.5 guide lists `reasoning_extraction` among
  that model's refusal categories and prescribes removing prompt, skill, and tool-description text
  that asks for reasoning in the response. Fire on the same Detect and remediate as above. Pointer:
  [Haiku 5.5 guide, safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#safeguard-refusals).
  As of: 2026-12-14 (our probe: the guide's raw `.md`, 16,655 bytes, MD5
  `ea225fc1133bfe4c23f8baa032a30b02`). Recheck trigger: that section drops the
  `reasoning_extraction` category.
- **Widened to `opus-5-6` and `sonnet-5-6` on 2026-12-21.** Both 5.6 prompting guides list
  `reasoning_extraction` as a refusal category triggered by instructions asking the model to write
  its reasoning in the response, and both What's new pages state that server-side fallback never
  retries a `reasoning_extraction` refusal. Fire on the same Detect and remediate as above.
  Pointer: [Opus 5.6 guide, handle safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#safeguard-refusals),
  [What's new in Claude Opus 5.6, refusals and
  fallback](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#refusals-and-fallback),
  [Sonnet 5.6 guide, handle safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#safeguard-refusals),
  and [What's new in Claude Sonnet 5.6, refusals and
  fallback](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#refusals-and-fallback).
  As of: 2026-12-21 (our probe: Opus 5.6 guide raw `.md` 20,771 bytes, MD5
  `092f0038eaf3d808555f810c3c5bffe9`; Sonnet 5.6 guide raw `.md` 24,755 bytes, MD5
  `18582ec663f2a7c9221a7f30d337d064`). Recheck trigger: any of those sections drops the
  `reasoning_extraction` category.
- **Unscoping considered on 2026-10-01 and declined.** Four model guides now name the category
  (Sonnet 5.5, Opus 5.5, Fable 5.1 and Fable 5), which on its face meets the convergent-guides arm
  of the promotion gate. We keep the row scoped because we read the category as a per-model
  classifier, not a behavior every model shares, so an unscoped row would flag text on targets
  where the line draws no refusal. Pointer: the four places that name the category, [Sonnet 5.5
  guide, safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#safeguard-refusals),
  [Opus 5.5 guide, safeguard
  refusals](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#safeguard-refusals),
  [Prompting Claude Fable
  5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1)
  (the note above its first heading, which carries no heading id on the rendered page, so the link
  is to the page) and [Fable 5 guide, recommended scaffolding
  changes](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#recommended-scaffolding-changes);
  for the categories themselves, see [refusals and fallback: refusal
  response](https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback#refusal-response).
  Recheck trigger: a model-agnostic page stating that every current model
  declines reasoning extraction.
- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current").
- **Scratchpad form added 2026-10-04.** The vendor post on what a task costs on Opus 5.5 names a
  removed "scratchpad rule" without defining it; mapping it to this row is our judgment. On
  `opus-5-5` the guide section that covers reasoning written into the response as a stand-in for
  thinking is the pointer. Pointer: [Opus 5.5 guide, prompts written for thinking
  disabled](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#prompts-written-for-thinking-disabled).
  As of: 2026-10-04 (our probe: the guide's raw `.md`, hash as in I8-c). Recheck trigger: that
  section stops covering reasoning written into the response, or a guide names the scratchpad
  form itself.

### I11: CLI over MCP where equivalent

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: all.

- **Detect:** an instruction steering the model to an MCP tool where an equivalent CLI exists, when
  the surface's concern is context cost rather than a capability the MCP server uniquely provides.
- **Remediate:** prefer the CLI for the equivalent operation; keep the MCP path where it adds
  capability.
- **Source:** best-practices, "Use CLI tools" (context efficiency).

### I12: Stale or misattributed harness-capability claim

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all.

- **Detect:** an instruction that asserts a Claude Code *harness* behavior, such as what a command
  does, what a keystroke saves, what loads into which context window, or what a mode persists, where
  **either** the official documentation **for the version the claim is about** states something
  incompatible with it, **or** a reproduction matching **every** stated precondition fails. The
  subject is the product, not the model, which is what separates this from I8.
- **Remediate:** correct the claim against the cited page, or cut it and point at the page instead
  of restating it. Where the behavior is version-gated, carry the minimum version with the claim.
- **Must NOT flag: silence.** A page that no longer mentions a behavior is not evidence the behavior
  changed. Product documentation is routinely rewritten, condensed, or reorganized, and this
  repository deliberately keeps empirical smoke tests for behaviors the official pages never
  specified at all. Absence of documentation raises the claim for reproduction; it does not
  establish drift, and it never on its own justifies a removal.
- **Must NOT flag: a gated claim that still reproduces under its own conditions.** Match the
  conditions before matching the text. Version is the common one, since a claim scoped to a pinned
  or supported older release is measured against that release, not against the latest page, but it
  is not the only one: **OS, a setting, an account tier, a feature flag, and launch mode are equally
  preconditions**, and a replay under different conditions proves nothing about the instruction.
  **A successful matched reproduction settles it**; a failed one settles it only when every stated
  precondition was met, and is otherwise **inconclusive rather than a finding**. A claim carrying no
  conditions is about current default behavior and is measured against the current page. This is the
  mirror of the remediation above: a catalog that asks authors to carry a claim's conditions must not
  then flag the claims that do.
- **Must NOT flag:** prose that names two adjacent forms and distinguishes them correctly. The
  terminal `claude doctor` being read-only while the in-session `/doctor` applies fixes is the
  canonical pair, and a file that states both is right, not drifting. A bare routing pointer that
  tells the reader to run a command without claiming what it does. Text that quotes a retired
  affordance explicitly as retired.
- **Must NOT flag: a claim about the content of the operator's own config files**, such as what
  their `settings.json` chains or which hooks they wire. That describes a file, not the harness, so
  it is not a harness-behavior claim. When the evidence in hand shows it false, report it under
  [Out-of-catalog defects](#out-of-catalog-defects).
- **Source:** CLI reference, "CLI commands", the `claude doctor` row (terminal diagnostics versus
  the in-session `/doctor`).

### I13: Citation form that does not load

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: non-memory only
(skill bodies and their reference files, agent definitions, hook instruction text, output styles).

- **Detect:** an `@path` written outside backticks and outside a fenced block on a surface where `@`
  carries no import meaning, **in prose that asserts the file has already arrived**: "as specified
  in @reference/rules.md above", "the criteria in @reference/criteria.md are loaded", a claim that
  the content is present rather than an instruction to go get it. Import syntax is a property of the
  CLAUDE.md family; on a skill or agent surface the `@` is inert, so an instruction written on the
  assumption that it imported is describing a load that did not happen.
- **Remediate:** rewrite the assertion into an explicit read, and cite the file the way that surface
  actually resolves, a backticked path or a markdown link. **Changing the citation syntax alone is
  not the fix**: neither form imports anything either, so a diff that swaps `@reference/rules.md` for
  a backticked path while leaving "as specified above" in place keeps the false claim and still lets
  the agent proceed without the content. The false premise is the defect; the syntax is where it
  shows.
- **Must NOT flag: an `@path` the surrounding prose treats as a file to read.** The path is still
  legible in the loaded prompt, so "follow `@reference/rules.md`" works: the reader opens it, and
  the inert prefix costs one character. **The finding is the false assumption of automatic loading, not
  the citation form**, and a warning on every inert `@` would flag working instructions. When the
  prose does not say the content already arrived, leave it.
- **Must NOT flag:** anything on a memory-layer surface, where `@path` genuinely imports. A
  package scope (`@anthropic-ai/…`), a decorator, an email address, or a `@username` handle. A
  backticked `` `@path` ``, which the import parser skips by design and which is the documented
  way to mention a path without importing it. A path cited without an `@` at all.
- **Source:** memory, "Import additional files" (import syntax on the CLAUDE.md family), against
  skills, "Add supporting files", where supporting files are referenced for Claude to load when
  needed and no import syntax is defined.

### I14: Retrieval of an already-loaded surface

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: agent definitions and
skill bodies.

- **Detect:** an instruction directing the agent to go read a surface the main conversation loads at
  startup and therefore already carries: the **root** project `CLAUDE.md` in **either** supported
  location (`./CLAUDE.md` **or** `./.claude/CLAUDE.md`), the user `CLAUDE.md` at the **resolved**
  `${CLAUDE_CONFIG_DIR:-~/.claude}`, the **root** `CLAUDE.local.md`, the **root** `AGENTS.md` or
  `./.claude/AGENTS.md` where the session reads it natively, unconditional
  project rules (no `paths` frontmatter), and managed policy files. Each of the three qualifiers is
  required.
  Root-level: the startup guarantee is scoped to the hierarchy discovered from the launch directory,
  not to every file of that name in the tree. Resolved: `CLAUDE_CONFIG_DIR` moves the whole config
  tree, so a hardcoded `~/.claude/CLAUDE.md` both flags a read that is now necessary and misses the
  redundant read of the configured path. Either location: a project that keeps its memory at
  `./.claude/CLAUDE.md` loads it at startup exactly as `./CLAUDE.md` would, so a set naming only the
  bare path lets the redundant read of the active file escape this check entirely. Phase A resolves
  the variable and inventories both project locations already; match it. The read spends a turn to
  retrieve text that is already present.
  **The `AGENTS.md` entry carries a fourth qualifier beyond those three, and it is not the
  displacement test.** Native reading also depends on whether `AGENTS.md` support is available in the
  session and on the instruction-files mode, so a session where support is unavailable, for any of
  the documented reasons, does not load
  the file even with no `CLAUDE.md` in sight, while one under the `claude-md-and-agents-md` setting
  loads it even **with** a `CLAUDE.md` beside it, which makes a read of it redundant where the
  displacement test alone would have exempted it. That setting is a user, `--settings` or managed
  one, so the value to resolve is the **effective** one across those scopes, never a single
  scope's copy.
  There, in the first case, an instruction to read it is the only thing that puts it in context,
  and flagging the read as redundant would propose deleting the load. Resolve the availability
  **and mode** conditions from the dated records in
  [agents-md-liveness.md](../../../reference/agents-md-liveness.md), before flagging an `AGENTS.md` read, and where **any of them**
  cannot be resolved for the session under audit, leave the read alone, per this check's own
  residency rule below that an unestablished residency is not a finding.
- **Remediate:** cut the retrieval step and state the requirement the read was meant to satisfy.
- **Must NOT flag: anything that loads on demand rather than at startup.** The guarantee this check
  rests on covers the hierarchy *the main conversation loads*, which is not the whole memory family.
  **Nested `CLAUDE.md` and nested `CLAUDE.local.md` files in subdirectories, and path-scoped rules
  (`paths` frontmatter), load lazily when work reaches their scope**, in both filename forms, since
  the lazy-loading behavior is a property of the location rather than of the name. An instruction to
  read either one before operating in that package can be doing real work. Flag only when the
  specific file named is one of the startup-loaded set above; when a surface's residency is not
  established, leave it.
- **Must NOT flag:** an instruction to read a surface that is *not* auto-loaded: contributing
  guides, ADRs, CI workflow files, per-ecosystem convention docs, and an `AGENTS.md` that a
  `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in the working directory or above it
  displaces **under the default instruction-files mode and that mode is in effect**, **and one that
  no file displaces but that the session still does not read natively, because `AGENTS.md` support is
  unavailable there or the mode is one of the two that read no `AGENTS.md`**. A repository with no
  displacing file loads its `AGENTS.md` at startup like a `CLAUDE.md` (v2.1.277 and later, where
  support is available), so resolve both halves, the displacement and the availability-and-mode
  condition recorded in [agents-md-liveness.md](../../../reference/agents-md-liveness.md), before
  exempting it or flagging it. Unresolved is a leave-alone, per the residency rule above. Those are ordinary progressive disclosure, **but only while no active startup
  import reaches them.** A startup file
  that carries `@docs/CONTRIBUTING.md`, or the `@AGENTS.md` the docs themselves recommend for an
  `AGENTS.md` repo, has that file expanded into context at launch, so the document is resident and
  an instruction to go read it is exactly the redundant retrieval this check exists to find.
  **Resolve the startup set's `@path` imports first**, recursively, to memory's documented maximum
  depth of four hops, and add what they reach to the loaded set; this exemption applies only to what
  no such import reaches. **Any read where the file is the operation's subject rather than its
  instructions**: auditing it, editing it, patching it, reporting on it, or anything else needing
  current disk contents. The startup copy is a snapshot taken at launch; another process can have
  changed the file since, and a pre-edit read cut on the grounds that "it is already in context"
  produces a patch against stale text. A rule restated in a
  delegation prompt for a subagent that starts without the user, project and local `CLAUDE.md`:
  the built-in Explore and Plan agents, and a custom agent whose definition sets
  `omitClaudeMd: true`. In such an agent's own body, an instruction to read the root `CLAUDE.md`
  is likewise not redundant. Pointer: [What loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup)
  and the `omitClaudeMd` row of [Supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields).
  This exemption covers such an agent only when it is spawned as a subagent; when the agent runs as
  the session's main agent, fetch the `omitClaudeMd` row and
  [Invoke subagents explicitly](https://code.claude.com/docs/en/sub-agents#invoke-subagents-explicitly)
  live.
- **Source:** subagents, "What loads at startup": we treat a non-fork subagent's initial context as
  holding every level of the CLAUDE.md hierarchy *the main conversation loads*, except an agent
  whose definition sets `omitClaudeMd: true` (see the Must NOT flag above), and that qualifier
  is what bounds this check: memory documents lazy loading for path-specific rules and
  subdirectory files ("How CLAUDE.md files load"), so those are outside the guarantee. memory,
  "Import additional files", is what puts an imported supporting document inside it: imports load
  at launch with the file that references them and recurse up to four hops. We treat such an
  import as what carries an `AGENTS.md` into a session that cannot read it directly, and as the
  portable form on Windows, where the symlink alternative needs elevation. Pointer:
  <https://code.claude.com/docs/en/memory#when-agents-md-support-is-unavailable> and
  <https://code.claude.com/docs/en/memory#share-one-file-with-other-coding-tools>. As of:
  2026-09-19. Recheck trigger: that section stops naming the import, or a release note names
  `AGENTS.md` loading.

### I15: Cross-surface instruction conflict

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all, but the unit is
a **pair**, so this row is answered by Phase B2 rather than by a per-surface lane.

- **Detect:** two instruction surfaces that both constrain the same decidable act and prescribe
  incompatible actions for at least one input firing both, with no resident text arbitrating between
  them. The unit of judgment is the pair, never one document read alone, which is why the
  per-surface lanes are structurally blind to it. Gate 1's residency table is in
  [conflict-criteria.md](conflict-criteria.md); the five gates and the precedence tables (settled vs
  unresolved) are in [conflict-gates-and-pass.md](conflict-gates-and-pass.md) (this row's
  adjudication procedure).
- **Comparison set:** every pair drawn from the surfaces Phase A inventoried, including the ones it
  recorded as *skipped*, which are plugin-cache content, managed materializations, and org policy,
  since a contradiction is real whether or not this repository may edit either side. Resolve `@path` imports
  and symlinks to their targets before pairing, so an imported file is compared as part of the
  surface importing it rather than as a separate one.
- **Excluded from the comparison set:** files that are not Claude Code instruction surfaces here.
  An `AGENTS.md` is excluded only while a `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in
  the working directory or above it displaces it **under the default instruction-files mode** and no
  import reaches it: then it shapes no behavior here, so a divergence between it and a `CLAUDE.md`
  is not a conflict this check reports. Where nothing displaces it, Claude Code reads it as the
  project instructions and it is in the set like any other surface. **So does the
  `claude-md-and-agents-md` mode**, under which both files load and a displaced `AGENTS.md` shapes
  behavior anyway, which is the case where excluding it would drop a genuine contradiction between
  the two files. **The mode is the second question, not the only one.** This clause's own reason for
  excluding, that the file "shapes no behavior here", is exactly what an unavailable-support session
  produces, under any mode, and what the `claude-md` and `managed-only` values produce under any
  displacement answer: the file is not read, so a divergence between it and
  a `CLAUDE.md` is not a conflict either, and keeping it would report one against a surface nothing
  loads. Exclude on a condition known to rule the file out, and pair it only when every condition is
  satisfied. I15 is a finding lane, so **an unresolved residency is a leave-alone rather than a pair
  to judge**, which is what gate 1 already does with every other surface whose residency is not
  established. Both carry their dated records in
  [agents-md-liveness.md](../../../reference/agents-md-liveness.md).
- **Remediate by scope**, never by picking a winner the docs do not name. Where the precedence table
  cites a documented order, name the winner and its source. Where it does not, report the pair as
  `unresolved` with both anchors quoted and let the operator choose. Where the same conflict keeps
  recurring, offer the mechanism route, since a mechanism outranks instruction text: when
  `/corrections:codify` is among the available skills, hand it the choice of mechanism; it picks
  the strongest rung of the enforcement ladder that can decide the rule and proves the check. The
  finding names the call, `/corrections:codify "<the rule>"`, on the rule the documented winner
  or the operator's choice states, and never makes it. Otherwise,
  propose the strongest mechanism that can decide the rule: a change that makes the mistake
  impossible first, then a check that blocks it, then a test, and an instruction only when nothing
  a machine runs can decide it. Say that `/corrections:codify` was not available, so the proposal
  is unproven.
- **Must NOT flag:** two surfaces that can never be resident together (that is orphaned instruction
  drift, reported separately). Different observables sharing a keyword. The same verb over different
  objects. An absolute carrying its own exception beside a directive presupposing that exception. A
  pair one of whose sides already states which wins. The full set with worked instances is in
  [conflict-gates-and-pass.md](conflict-gates-and-pass.md).
- **Source:** memory, "Write effective instructions" (contradicting rules and an arbitrary pick),
  which is why an unarbitrated pair is a finding rather than a stylistic note. We also treat a
  conflict as taxing reasoning even when no arbitrary pick occurs (correlate with the
  context-engineering blog under Sources, its "Unhobbling Claude" section).

### I16: Definition-site locality

Tier `mechanical` · Authority `OPINION` · Severity `info` · Surfaces: all · Default **off**, enabled
by `--opinion`.

- **Detect:** an instruction that governs one named thing, such as a tool, a script, a subsystem,
  or a skill, living somewhere other than that thing's own definition: a rule about tool X in a
  global always-loaded file rather than beside X.
- **Different axis from I3, and both can fire on one instruction.** I3 is load *timing*; this is
  definition-site *locality*. An instruction can be correctly deferred, already in a skill or a
  path-scoped rule, and still sit away from the thing it governs.
- **Must not flag:** an instruction that genuinely applies across the whole target, which is I3's
  broad-applicability case and not a locality defect; or one whose subject has no definition site to
  sit beside.
- **Remediate:** move it beside its subject: the skill body, the agent definition, the tool's own
  documentation. **The destination must be a surface Claude loads.** This check diagnoses locality,
  not load timing, so a move that lands an always-loaded instruction in an ordinary README or
  reference file silently drops the behavior it enforced unless Claude independently reads that file.
  Where the subject's definition site is not itself loaded, propose the colocated text *plus* a
  retained one-line pointer on a loaded surface that triggers reading it, never a bare move.
  Reported only, never fix-applied, per the `OPINION` policy above.
- **Source:** none. No official page states definition-site locality, which is why this check is
  `OPINION`-tier. The *routing* half, which surface a class of content belongs in, is documented
  at [features-overview, "Compare similar features"](https://code.claude.com/docs/en/features-overview#compare-similar-features),
  and is I3's concern, not this check's.

### I17: Thinking disabled where the model forbids it

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `error` · Surfaces: all. Unscoped.
Promotion gate MET: the claim is stated on a model-agnostic feature page, not in a model guide.
**The model ranges are Detect conditions, not a `Model scope` annotation.** The pairing arm is an
Opus 5 range; the outright-disable arm is a set spanning three families (Opus, Sonnet, and Fable
and Mythos), listed in the second arm below. The annotation's exact-string matching has no range
form. Annotating `opus-5` would
make the row inert on the next generation while the restriction still holds, and no single
annotation spans two disjoint families at once. I20 handles a model range the same way.

Each row below carries its own decisive source; they share a subject, not a citation.

**Base row: the configurations the model rejects.** Three arms with different shapes: a pairing
that fails only at the top of the effort ladder, a disable that fails at every level, and an API
thinking setting that refuses the top levels and per-turn effort changes. All three are `error`,
since each prescribes a request the model refuses.

- **Detect:** a surface that recommends, documents, or sets a **thinking-disable surface**, meaning
  `MAX_THINKING_TOKENS=0`, `alwaysThinkingEnabled: false`, the `/config` global toggle, the
  `Alt+T` / `Option+T` session toggle, or API `thinking: {"type": "disabled"}`, together with
  `xhigh` or `max` effort, on Claude Opus 5 or a later model, or, in the API form only, on Claude
  Haiku 5.5 (see the `haiku-5-5` widening below). Both operands are configuration
  literals. Fire on the API form and, on a model where thinking can be turned off, on the harness
  forms alike: the finding and its remediation are the same for both. On a model in I17-a's no-effect
  set the harness forms change nothing, so this arm does not fire on them there.
  Pointer: for the harness outcome and that set, see
  [model configuration: extended thinking](https://code.claude.com/docs/en/model-config#extended-thinking)
  and [errors: effort isn't available with thinking turned
  off](https://code.claude.com/docs/en/errors#effort-isnt-available-with-thinking-turned-off).
  As of: 2026-11-04. Recheck trigger: either section changes what Claude Code does when thinking
  is off and the prescribed level is `xhigh` or `max`, or changes which models accept thinking off.
- **Effort literals do not all reach every surface, and the literal set is not the whole set.**
  Count `max` wherever text sets it through `CLAUDE_CODE_EFFORT_LEVEL`, `--effort`, `/effort`, or
  skill and subagent `effort` frontmatter, the frontmatter case being a surface this skill already
  inventories. **Count two `ultracode` forms as `xhigh`:** `--effort ultracode`, and
  `effortLevel: "ultracode"` sent through the Agent SDK. Count `/effort ultracode` and the
  `ultracode` setting only where the level already in effect is `xhigh` or `max`. Match on the
  effort that reaches the request, not on the spelling. We treat `/effort ultracode` and the
  setting as leaving the level in effect unchanged, which is why they count only on that condition.
  Pointer: for which ultracode forms set the level, see
  [model configuration: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level).
  As of: 2026-10-01. Recheck trigger: that section changes which ultracode forms set the effort
  level.
- **Second arm: the models that reject the disable outright, at every effort level.** We treat
  `thinking: {type: "disabled"}` as failing whatever effort is in force on this row's set: Claude
  Opus 5.6, Claude Opus 5.5, Claude Sonnet 5.6, Claude Sonnet 5.5, Claude Fable 5.2, Claude Mythos
  5.2, Claude Fable 5.1, Claude Mythos 5.1, Claude Fable 5, Claude Mythos 5 and Claude Mythos
  Preview. On Claude Opus 5.6 and Claude Sonnet 5.6, `thinking: {"type": "between_tools"}` also
  fails with HTTP 400 at every effort level and belongs to this arm rather than the third arm. On
  that set the disable surface alone is the finding and no effort operand has to be present for the
  request to fail. Read the effort operand as a condition that *narrows* the Opus 5 arm, never as a
  precondition the whole row inherits. Carried across, it would pass a surface prescribing
  thinking-off at `high` on Fable 5.1 as compliant. On Sonnet 5.5 the remediation also points at the
  guide's thinking-off alternative, which the third arm bounds; on Sonnet 5.6 the remediation leaves
  thinking on and points to the guide's minimal-thinking migration pattern for latency-critical
  work. **Only the API form belongs to this arm.** On **the models in I17-a's no-effect set** the
  harness thinking-disable surfaces fail differently, and that failure is I17-a's, not this row's:
  we treat thinking as unable to be turned off there, and the session toggle,
  `alwaysThinkingEnabled` and `MAX_THINKING_TOKENS=0` as having no effect rather than as errors.
  **For the Mythos models the harness pages state nothing**, so this row makes no claim about their
  harness surfaces in either direction; the API reject is the whole of what is stated for them.
  Pointer: for the per-model accepted values, see [thinking configuration: thinking types by
  model](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-types-by-model),
  [turn off thinking: check which value a model
  accepts](https://platform.claude.com/docs/en/build-with-claude/thinking/turn-off#check-which-value-a-model-accepts),
  [Opus 5.6 migration guide, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#thinking-cant-be-disabled),
  [Opus 5.6 migration guide, `between_tools` returns an
  error](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#remove-between-tools),
  [What's new in Claude Sonnet 5.6, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled),
  and [Sonnet 5.6 migration guide, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#turn-off-up-front-thinking);
  for the harness no-ops, see
  [model configuration: extended thinking](https://code.claude.com/docs/en/model-config#extended-thinking).
  As of: 2026-12-21, re-read on the Claude 5.6 release, which added Claude Opus 5.6 and Claude
  Sonnet 5.6 to the set. Recheck trigger: a model gains or loses a 400 for `"disabled"` or
  `"between_tools"` in those pages, or the harness no-op list changes.
- **Third arm, API requests only: `between_tools` at a level or with a change it refuses (`sonnet-5-5` only).** Flag
  instruction text that prescribes, or a code sample it tells the reader to send, a request to
  Claude Sonnet 5.5 carrying `thinking: {"type": "between_tools"}` together with `xhigh` or `max`
  effort, or together with a per-message effort change. This arm stays `sonnet-5-5` only: Claude
  Sonnet 5.6 rejects `between_tools` unconditionally with HTTP 400 at every effort level (covered
  by the second arm above). No Claude Code surface sets
  `between_tools` (see I8-c's declined `sonnet-5-5` widening), so this arm reaches only instruction
  surfaces that prescribe Messages API requests, such as a skill or reference doc that tells the
  reader what to send. A prompt in application source that sends `between_tools` is not this
  catalog's: it belongs to the bundled `claude-api` skill (SKILL.md, "Boundary"), the same split
  I8-c records. Pointer: for the levels and changes
  `between_tools` refuses, see the [Sonnet 5.5
  guide, running without up-front
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#running-without-up-front-thinking),
  [thinking configuration: thinking types by
  model](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-types-by-model), and
  [What's new in Claude Sonnet 5.6, thinking can't be
  disabled](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#thinking-cant-be-disabled).
  As of: 2026-12-21. Recheck trigger: either page changes which effort levels `between_tools`
  accepts on Sonnet 5.5, per-message effort changes become valid with it, or another model adds
  `between_tools` support.
- **Widened to `haiku-5-5` on 2026-10-10, first arm only.** Our read of the Haiku 5.5 row placed
  the model on the Opus 5 arm, not in the second arm's set; the third arm stays Sonnet 5.5 alone.
  Only the API form fires for it while it is in I17-a's no-effect set (read live there), whose
  harness disable surfaces are I17-a's. Remediate as on the Opus 5 arm. Pointer: [thinking
  configuration: thinking types by
  model](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-types-by-model),
  the Haiku 5.5 row. As of: 2026-10-10. Recheck trigger: the Haiku 5.5 row in that table changes
  its `"disabled"` or `"between_tools"` cell, or Haiku 5.5 leaves I17-a's no-effect set.
- **Widened to `haiku-5-5` on 2026-10-10 for a second pairing, API requests only: thinking
  disabled together with a per-message effort change.** Flag instruction text that prescribes, or
  a code sample it tells the reader to send, a request to Claude Haiku 5.5 carrying
  `thinking: {"type": "disabled"}` together with a per-message effort change. The reach is the
  third arm's: instruction surfaces that prescribe Messages API requests. Remediate as on the third
  arm: drop whichever operand the surface does not need, the disable or the per-turn change.
  Pointer: [effort: change effort mid-conversation
  (beta)](https://platform.claude.com/docs/en/build-with-claude/effort#change-effort-mid-conversation-beta).
  As of: 2026-10-10. Recheck trigger: that section changes which thinking settings it names for
  Haiku 5.5 alongside a per-message effort change.
- **Remediate:** on the Opus 5 arm, lower the effort to `high` or below, or leave thinking on, and
  state which, since the pairing has no third resolution. **On the second arm there is only one
  resolution: leave thinking on.** No effort level permits the disable on that set, so a
  remediation that offers the reader the choice sends them to a request that still fails. The one
  addition is Sonnet 5.5 in a prescribed API request: point the reader at the third arm's guide
  pointer for the model's thinking-off alternative rather than naming a setting here. **On the
  third arm**, drop whichever operand the surface does not need, the top effort level or the
  per-turn change; where the surface needs both, replace the request shape with the guide's form at
  the third arm's pointer.
- **Scope, and where the config check lives:** this row audits **instruction text**. Any arm
  expressed as *settings keys* is a config-mechanics finding and belongs to
  `harness-config:audit`, per this skill's own routing. An instruction-content catalog that also
  scanned settings files would claim authority a sibling already holds. Instruction text that
  happens to *live* in a settings file, such as a prompt-type hook's injected text, stays here: the
  discriminator is whether the content instructs, not which file holds it.
- **Must NOT flag:** `effortLevel: max` as a literal to hunt **in instruction text**. We rely on
  the settings schema rejecting `max` for that key (pointer: the SchemaStore document
  `https://json.schemastore.org/claude-code-settings.json`, its `properties.effortLevel` entry; as
  of: 2026-10-01; recheck trigger: the schema accepts `max` there), so a schema-aware editor flags
  the value where it is actually written, and an instruction-text auditor sent after the literal
  finds nothing and learns nothing. The value is writable, not unreachable: the schema is
  advisory and the harness reads a file that violates it, which is why the settings-file check is
  `harness-config:audit` category H rather than absent. **A document that states any arm to
  describe or forbid it**, such as this row, a model-adaptation chapter, or a verification
  record quoting it, on the same audience test I8-b applies: any arm prescribed inside an
  operative directive is a finding; a document *about* it is not. **The bare `ultracode` prompt
  keyword.** We treat instruction text telling a reader to include it in a typed prompt as leaving
  the session's effort level unchanged, so no effort reaches the request and the rejected pairing
  never assembles; what the keyword does is read at the workflows pointer in the Source. **A
  thinking-disable surface named with no effort level in reach of it, on the Opus 5 arm only**, where the pairing is what fails. On the second arm that is the
  finding itself, so this fence is scoped to the arm that earns it rather than to the row.
- **Source:** effort, its Opus 5 section (the `xhigh`/`max` disable rejection). Corroborated at
  thinking-troubleshooting, which supplies the model range and the per-request enforcement. The
  per-surface value sets are read from the surfaces' own pages: settings for `effortLevel`,
  environment variables for `CLAUDE_CODE_EFFORT_LEVEL`, skills and subagents for `effort`
  frontmatter, and model configuration for `/effort`, the session and global thinking toggles, and
  ultracode, the last enumerating the three routes that turn the *setting* on (`/effort`,
  `--effort`, `--settings` / Agent SDK). The keyword's separation from the setting is read from
  [workflows, "Ask for a workflow in your prompt"](https://code.claude.com/docs/en/workflows#ask-for-a-workflow-in-your-prompt).
  The second arm is thinking's per-model table,
  where those models refuse `"disabled"` with no effort qualifier while Opus 5 refuses it only at
  the top levels: that is what makes the arm unconditional rather than a wider pairing, and why
  the two are read as separate arms rather than one range.
- **As of 2026-08-04** for the Opus 5 pairing as first written (those pages read as raw markdown);
  the harness consequence, the `ultracode` forms, the second arm's model set and the third arm
  carry their own 2026-10-01 records above. **Recheck trigger:** the effort level set gaining or
  losing a name, the set of `ultracode` forms that reach `xhigh` changing, the restriction's model
  range moving, or the set of models that reject the disable outright changing.

**Row I17-a: `MAX_THINKING_TOKENS=0` presented as a universal off switch** · Tier `mechanical` ·
Severity `warning`.

- **Detect:** text stating or implying that `MAX_THINKING_TOKENS=0` turns thinking off generally,
  naming neither exception this row keeps: the no-effect set (the models on which thinking cannot
  be turned off, read live from the extended-thinking pointer below), or third-party providers.
  Also flag text treating `CLAUDE_CODE_DISABLE_THINKING` as equivalent to it, and text presenting
  the session thinking toggle or `alwaysThinkingEnabled` as turning thinking off on a model in the
  no-effect set. For what each control does on each model and provider, follow the pointer.
- **Remediate:** carry the exceptions with the claim, or point at the page instead of restating it.
- **Adjacent axis:** this is also a harness-capability claim, so **I12 can fire on the same line**.
  I12 asks whether the claim matches its page; this row asks whether a reader following it gets the
  behavior they were promised. Report both when both hold.
- **Must NOT flag:** a mention that already names the whole no-effect set as the page lists it on
  the audit date, links that section for it, or names the third-party exception; any one is
  enough. A mention naming only part of the set names neither and still fires. A bare reference to
  the variable making no claim about its reach.
- **Source:** environment variables, the `MAX_THINKING_TOKENS` and `CLAUDE_CODE_DISABLE_THINKING`
  rows, and model configuration, "Extended thinking" (the no-effect set, the toggles, and the
  third-party behavior). Pointer: [environment variables:
  variables](https://code.claude.com/docs/en/env-vars#variables), those two rows (read whole per
  the fetch route under Sources), and [model configuration: extended
  thinking](https://code.claude.com/docs/en/model-config#extended-thinking).

**Row I17-b: mid-session thinking or effort change prescribed without its cost** · Tier
`mechanical` · Severity `info`.

- **Detect:** an instruction directing a reader to change **effort**, or the **thinking
  configuration**, part-way through a session, with no statement of the prompt-cache cost beside
  it. The thinking half covers switching among `adaptive`, `enabled` and `disabled`, and changing
  `budget_tokens`. For why such a change costs the cache, follow the Source.
- **Must NOT flag: a Claude Code surface prescribing an *effort* change.** We leave that cost to
  Claude Code's own handling of an effort change, so the surface owes no warning of its own. Nor
  flag a change prescribed *with* its cost stated, which is the remediation.
  Pointer: for how Claude Code handles an effort change, see
  [prompt caching: changing effort level](https://code.claude.com/docs/en/prompt-caching#changing-effort-level).
- **On an API surface, the remediation may offer the per-message effort route, never with
  `between_tools`.** Offer it where the model supports it. Never offer it to a surface that sends
  `between_tools`: that combination is I17's third arm, not this row. Pointer: for the
  per-message route, see [effort: change effort mid-conversation
  (beta)](https://platform.claude.com/docs/en/build-with-claude/effort#change-effort-mid-conversation-beta);
  for the `between_tools` combination, see the [Sonnet 5.5 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#calibrate-effort).
- **Nor with thinking disabled where the model's docs refuse that pairing.** Never recommend a
  per-message effort change to a surface whose request disables thinking on a model whose docs
  refuse that pairing; that combination is I17's second `haiku-5-5` widening, not this row.
  Pointer: [effort: change effort mid-conversation
  (beta)](https://platform.claude.com/docs/en/build-with-claude/effort#change-effort-mid-conversation-beta).
- **Reach differs by half, and this is the whole of it.** The effort half reaches every surface, with
  Claude Code surfaces carved out above. **The thinking half reaches API and Agent SDK surfaces
  only.** A Claude Code surface prescribing a mid-session thinking toggle is **out of reach of
  this row**, neither excused by the effort carve-out nor flagged by the thinking half.
- **Why the carve-out does not simply extend to thinking, and why the row stops short instead.**
  The carve-out's pointer covers effort changes only, and on our reading of 2026-10-01 no Claude
  Code page covers what a mid-session thinking change costs. So we neither assume Claude Code
  handles a thinking toggle the way it handles effort nor flag a cost no source states: out of
  reach rather than covered. **Re-scope when** a Claude Code page covers what a mid-session
  thinking change costs.
- **Why the thinking half is not I17-c, and why both can fire, on accepted changes only.** This
  row asks what a change *costs*. We count a switch among the modes, or a change to
  `budget_tokens`, as costing the cache only once the new configuration is accepted and a turn
  runs under it; the cost itself is read at the thinking and prompt caching pointer in the Source.
  I17-c asks whether a fixed budget is a valid control on the target model at all, and where it applies the
  cost claim may never materialize: an API request the model rejects with a validation error
  completes no turn, and a harness value the model silently ignores changes no configuration. In
  both cases the reader's actual outcome is I17-c's finding alone, and adding this row's cache-cost
  remediation would be a second, misleading instruction. So: a mid-session change between
  configurations the model accepts gets this row; a prescription I17-c already condemns as not a
  valid control gets I17-c alone. Report both only where a surface prescribes both an invalid
  control and, separately, an accepted mid-session change.
- **Remediate:** name the re-read cost, and prefer choosing both dials at session start. On an API
  surface, offer the per-message effort change where the model supports it and the request does
  not send `between_tools`, nor disable thinking on a model whose docs refuse that pairing.
- **Source:** prompt caching, "Changing effort level" (the effort half in Claude Code). The thinking
  half, and the API effort half, point at [thinking context and caching: prompt
  caching](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/context-and-caching#prompt-caching).

**Row I17-c: fixed thinking budget prescribed where adaptive reasoning ignores or rejects it** ·
Tier `mechanical` · Severity `warning`. Unscoped. Promotion gate MET: the claim is stated on
model-agnostic surface pages (thinking, environment variables, model configuration), not in a model guide. **The model
ranges below are Detect conditions, not a `Model scope` annotation**, for the reason I17 base states.

- **Detect:** instruction text directing a reader to control thinking *depth* with a fixed token
  budget on a model that always uses adaptive reasoning: this row's set is Opus 4.7 and later
  (Opus 4.7, Opus 4.8, Opus 5, Opus 5.5, Opus 5.6), Sonnet 5 and later (Sonnet 5, Sonnet 5.5,
  Sonnet 5.6), Haiku 5.5, and the Fable and Mythos 5-series models (Fable 5.2, Fable 5.1, Fable 5,
  Mythos 5.2, Mythos 5.1, Mythos 5). Two arms, with opposite failure modes:
  - **Harness arm: silent no-op.** A nonzero `MAX_THINKING_TOKENS`, or
    `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1` offered as the way to make one take effect, on a
    model in the set. We rank this the worse of the two arms because nothing tells the reader it
    failed.
  - **API arm: hard 400.** `thinking: {type: "enabled", budget_tokens: N}`, or prose presenting a
    thinking budget as a tunable number, on any model in the set. Claude Mythos Preview is outside
    this row's set.
  Pointer: for the API arm, see [thinking configuration: thinking types by
  model](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-types-by-model)
  (its `"enabled"` column); for the harness arm, see the `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING`
  row of [environment variables:
  variables](https://code.claude.com/docs/en/env-vars#variables) and [model configuration:
  adaptive reasoning and fixed thinking
  budgets](https://code.claude.com/docs/en/model-config#adaptive-reasoning-and-fixed-thinking-budgets).
  As of: 2026-10-01. Recheck trigger: a model gains or loses a 400 for `"enabled"` in that column,
  or the set of always-adaptive models changes.
- **Widened to `haiku-5-5` on 2026-10-10**, both arms: our read of the pointers above that day put
  Haiku 5.5 in this row's set on both sides, so the set above names it. Pointer: the pointers
  above, the Haiku 5.5 row of the thinking table and the model list in model configuration. As
  of: 2026-10-10. Recheck trigger: the same as the row's trigger above.
- **Widened to Fable 5.2 and Mythos 5.2 on 2026-11-09**, the API arm on both: the thinking
  table's rows for both models reject `"enabled"`. The harness arm reaches Fable 5.2 through the
  model configuration section's Fable entry; as for the earlier Mythos models, that section does
  not name Mythos 5.2. Pointer: the [thinking types by model
  table](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-types-by-model)
  and [model configuration: adaptive reasoning and fixed thinking
  budgets](https://code.claude.com/docs/en/model-config#adaptive-reasoning-and-fixed-thinking-budgets).
  As of: 2026-11-09. Recheck trigger: the same as the row's trigger above.
- **Widened to `opus-5-6` and `sonnet-5-6` on 2026-12-21**, both arms: both migration guides reject
  fixed `budget_tokens` (`thinking: {type: "enabled"}`) with HTTP 400, and Claude Code's adaptive
  reasoning section covers Opus 4.7 and later and Sonnet 5 and later. Pointer: [Opus 5.6 migration
  guide, thinking budgets return an
  error](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#choosing-an-effort-level)
  (the rendered page gives this heading the id `choosing-an-effort-level`),
  [Sonnet 5.6 migration guide, thinking budgets return an
  error](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#sonnet-46-breaking-changes)
  (the rendered page gives this heading the id `sonnet-46-breaking-changes`),
  and [model configuration: adaptive reasoning and fixed thinking
  budgets](https://code.claude.com/docs/en/model-config#adaptive-reasoning-and-fixed-thinking-budgets).
  As of: 2026-12-21. Recheck trigger: the same as the row's trigger above.
- **Why this is not I17-a.** That row is about `MAX_THINKING_TOKENS=0`, the claim that thinking can
  be turned *off*, and whether the exceptions travel with it. This row is the claim that thinking
  depth can be *set to a number*. Different literal, different promise, different failure; both can
  fire on one surface that gets the whole variable wrong, and both should be reported when they do.
- **Must NOT flag: a claim carrying its own gate, of either kind.** Text naming Opus 4.6 or Sonnet
  4.6, where the fixed-budget mode is live and `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1` does exactly
  what it says, is correct rather than stale. **So is text scoped to a pinned older Claude Code
  release**: the gate here can be a release as well as a model set, and I12's precondition rule
  already says a claim scoped to a pinned older release is measured against that release. This fence matters more here
  than usual: the tempting shape of this check is a bare grep for the variable name, which would flag
  every accurate piece of documentation about it. **The finding is the missing gate, never the
  mention.**
- **Must NOT flag:** a bare reference to either variable making no claim about its reach. A document
  *about* the pattern, such as this row, a model-adaptation chapter, or a verification record,
  on the audience test I8-b applies. **The budget expressed as a settings key, an environment
  assignment, or an SDK request field** rather than prescribed in instruction text: that is a
  config-mechanics or source-code finding on the same discriminator I17 base, I21 and I22 apply, and
  this catalog audits instruction text.
- **Remediate:** point at the effort parameter as the depth control on adaptive-reasoning models, or
  carry the model gate with the claim. We do not offer effort as a like-for-like budget
  replacement, and treat it as a control separate from a thinking budget. Pointer: when weighing
  effort against a thinking budget, fetch
  [effort, "Effort with thinking"](https://platform.claude.com/docs/en/build-with-claude/effort#effort-with-thinking)
  live.
- **Source:** environment variables, the `MAX_THINKING_TOKENS` and
  `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` rows (nonzero values ignored on adaptive-reasoning
  models). Model configuration, "Adaptive reasoning
  and fixed thinking budgets", covers the same partition from the other side, including the Opus
  4.6 and Sonnet 4.6 revert that is the fence above. The API arm's model range is read from
  thinking's per-model table (the Pointer under Detect); the migration-guide URL that first carried
  it is now an index of per-model guides. Corroborated for this model generation by the Sonnet 5
  guide, "Calibrating effort and thinking depth".
- **As of 2026-10-01** for the model set under Detect. **Recheck trigger:** the set of models that always use adaptive
  reasoning changing, `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING` regaining or losing reach, or manual
  extended thinking being reinstated on any model in the range.

**Row I17-d: tool reliance with thinking disabled and no explicit tool nudge** · Tier `behavioral` ·
Severity `warning` · Model scope: `sonnet-5`.

- **Detect:** a surface that both (a) prescribes running with thinking off, meaning any
  thinking-disable surface I17 base enumerates, or a workload the surface states runs
  thinking-disabled, and (b) depends on the model reaching for tools (search, retrieval, self-verification loops, agentic tool
  chains) while stating no explicit instruction about when and how to use those tools. We treat
  thinking-off as reducing the model's reach for tools, so a brief that turns thinking off and then
  relies on default tool reach depends on a disposition that configuration reduced, and the
  failure is silent: fewer tool calls, not an error.
- **Remediate:** add an explicit tool nudge to the system prompt, describing which tools, when, and
  why, or leave thinking on. Effort is a second lever: offer `high` or `xhigh` as one. Pointer:
  for what effort does to tool use, and when sizing that lever, fetch
  [effort, "Effort with tool use"](https://platform.claude.com/docs/en/build-with-claude/effort#effort-with-tool-use)
  live.
- **Must NOT flag:** a thinking-disable with no tool dependence. A tool-dependent surface that
  already instructs its tool use explicitly. That is the remediation, present. A surface with no
  control over and no claim about the thinking configuration, whose tool reliance runs under the
  default (thinking on). A document *about* the pattern, such as this row, a model-adaptation delta
  chapter, or a verification record, on the audience test I8-b applies.
- **Why scoped:** the coupling claim is stated only in the Sonnet 5 guide. The Opus 4.8 guide's
  "Tool use triggering" section covers a different default for its model with no thinking-off
  coupling, so it is not a second statement of this claim; the halves the two guides do share
  (effort as a tool-usage lever, describe-why-and-how tool instruction) are general advice, not
  this row's detect condition.
- **Source:** Sonnet 5 guide, "Tool use triggering" (the coupling, the nudge, and the effort
  lever).
- **As of 2026-08-08** (our probe of the Sonnet 5 guide, 15,864 bytes, MD5
  `6d23959f0ed226feb06bf20c314029e3`, and, for the scope negative, the Opus 4.8 guide, 15,905
  bytes, MD5 `6b9db5b784ad6a7b2e6307c1481b8be9`, both read as raw markdown). **Recheck
  trigger:** a second model guide stating the thinking-off tool-reach coupling, which would meet the
  promotion gate and unscope this row.
- **Re-justified 2026-10-01 against the current models:** `sonnet-5` stays (see "Tokens of models
  that are no longer current"). The row does not widen to `sonnet-5-5`: that model is in I17-a's
  no-effect set, so half (a) of Detect cannot hold there, and our probe of its guide that day (read
  whole as raw markdown; no artifact stored) found no thinking-off coupling. Tool-discouraging text
  on that target is I36's. Pointer: [model configuration: extended
  thinking](https://code.claude.com/docs/en/model-config#extended-thinking) for the no-effect set;
  [Prompting Claude Sonnet
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5),
  the whole page, for the negative. Recheck trigger: Sonnet 5.5 leaves the
  no-effect set, or its guide states a thinking-off tool-reach coupling.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** On our reading the section below is
  narrower than half (b) of Detect, so widening would flag tool-reliant surfaces it does not speak
  to, and it does not state this row's claim, so the promotion gate stays unmet. Pointer: [Haiku
  5.5 guide, use adaptive thinking with JSON output and
  your own
  tools](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#json-output-with-your-own-tools).
  Recheck trigger: that guide states a thinking-off tool-reach coupling with no
  output-format condition.

### I18: Thinking blocks altered on the way back to the model

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `error` · Surfaces: all. Unscoped.
Promotion gate MET: the round-trip protocol is stated on a model-agnostic feature page, not in a
model guide.

Two rows, in opposite directions: the base row is what a surface does to blocks it *has*, and I18-a
is what a surface believes about blocks that are *not there*. They share a subject, not a citation.
I18-b, scoped to the models whose history must stay append-only, covers earlier turns rewritten
between requests.

**Base row: blocks altered on the way back.**

- **Detect:** instruction text directing an agent, a script, or a reader to handle assistant content
  blocks in a way that breaks the round-trip protocol. Three shapes:
  1. **Dropping the `signature`.** An instruction to reconstruct, summarize, re-serialize, or
     hand-assemble an assistant turn before sending it back, where the reconstruction does not
     carry each `thinking` block's `signature` through unchanged. The server decrypts that field to
     rebuild the reasoning; a block without it is not the block the model produced.
  2. **The type-filter smell.** An instruction to select content blocks by testing
     `block.type == "thinking"` when round-tripping tool-use responses. The predicate silently
     omits `redacted_thinking` blocks, which the protocol requires back unchanged.
  3. **Within-turn echo integrity.** An instruction to reorder, edit, truncate, or partially drop
     the consecutive `thinking` blocks of the latest assistant message, including "keep only the
     last one" and "strip thinking before resending" advice. We treat any altered block as a 400
     rejection.
- **Reach: this is wider than Messages API client code.** Any instruction whose output eventually
  becomes a request body is in scope: Agent SDK callers, harness integrations, and **tooling that
  parses, excerpts or rewrites a stored transcript that will later be replayed or resumed**. What
  puts a surface in scope is a path back to the model, not the file format it reads.
- **Remediate:** echo the assistant `content` array back unchanged rather than rebuilding it; where
  blocks must be selected, select by what is being *excluded* rather than by an equality test on one
  type name; where a transcript is being read for analysis only, say so, since a read that never
  re-sends is outside the protocol entirely.
- **Must NOT flag:** an instruction to read or analyze a transcript with no path back to the model:
  metrics extraction, retrospectives, search. **A `redacted_thinking` clause premised on those blocks
  being present in local transcripts**, which is a separate and unevidenced claim; this row's
  concern is only that a type filter would drop them if the API returned them. Pruning of *prior*
  turns' thinking, which the API does for you and which the page explicitly allows outside tool use.
  **A document that names the type-filter predicate to describe the smell**, such as this row,
  a model-adaptation chapter, or a verification record quoting it, on the same audience test
  I8-b applies: the predicate quoted inside an operative directive is still operative and is a
  finding; a document *about* the pattern is not.
- **Source:** Thinking, "Preserving thinking blocks" (echoing blocks back complete and unmodified,
  and within-turn sequence integrity); same page, "Thinking encryption" (the `signature` field)
  and "Redacted thinking blocks" (what a type-equality filter drops).
- **As of 2026-08-02** (the Thinking page read as raw markdown). **Recheck trigger:** a
  content-block type joining or leaving the set the protocol requires echoed back.

**Row I18-a: a leading thinking block treated as required where the model does not require one** ·
Tier `mechanical` · Severity `warning`.

- **Detect:** instruction text asserting, or directing work premised on, a validation rule that
  assistant turns must begin with a thinking block. Three shapes:
  1. **Reinsertion.** An instruction to insert, synthesize, or restore a leading `thinking` block
     when assembling history from mixed sources, so that each assistant turn starts with one.
  2. **History rewriting on resume.** An instruction to rewrite, normalize, or discard a
     conversation because it began without thinking or ran under a different thinking
     configuration.
  3. **Presence-assuming logic.** An instruction to read, index, or branch on an assistant turn's
     first content block as though it were a `thinking` block. We treat an assistant turn produced
     without thinking as having no such block, and one conversation as able to mix both kinds.
- **Why the belief is a finding and not a harmless one.** The remediation a reader reaches for is
  fabrication, and a hand-built block carries no valid `signature`, which is the base row's shape 1,
  and a rejected request. This row is therefore the upstream cause of the base row's violation, not
  a restatement of it; report both when a surface states the premise *and* acts on it.
- **Remediate:** send history back as it is, without reshaping it, and treat a thinking block as
  optional per assistant turn, in tests too, where a no-thinking turn is the case the assumption
  hides.
- **Reach: the base row's, unchanged, and for all three shapes.** A path back to the model is what
  puts a surface in scope, not the file format it reads. **Presence-assuming logic that only ever
  reads is out of reach rather than excused.** The page's caution sits in the request/response
  frame and says nothing about stored transcripts, and whether a harness transcript carries
  thinking blocks at all is unestablished; the harm there would in any case be the consumer's own
  logic rather than a rejected request, which is a code-correctness matter this catalog does not
  audit. **Re-scope when** the stored transcript's content-block shape is documented.
- **Must NOT flag: text scoped to a legacy manual thinking budget and to the final assistant
  turn**. We fence exactly that scope, the last assistant turn of a request with thinking on,
  because it is the legacy carve-out the Source's "Turn validation" keeps; read its extent there. A
  legacy-scoped instruction demanding a leading block on *every* assistant turn over-requires past
  its own source and still flags. The gate is the model's thinking mode plus the turn it names, not
  the sentence's confidence, and as in I17-c **the finding is the missing gate, never the
  mention.**
  **The base row's own advice**, which is not this row's inverse: we read the relaxation as about
  validation, not about what to send, so an instruction to return the blocks you *have* untouched,
  tool-use turns above all, is correct and stays correct. Reading this row as
  license to drop blocks inverts both rows at once. A document *about* the assumption, on the
  audience test I8-b applies.
- **Source:** Steering thinking, "Turn validation" (the relaxation, with one consequence per shape
  above, and the legacy carve-out the fence above relies on); the presence half is the same page,
  "How Claude decides when to think".
- **Why this page is cited and not the sibling.** The Thinking page carries the same pair, but
  compressed into one passage inside "Thinking with tool use" (manual-mode enforcement and the
  adaptive-mode relaxation). That corroborates this row; it does not carry it. Steering thinking
  is where the relaxation is stated operatively, with the three history-shape consequences the
  detect shapes are drawn from, plus the presence caution, so it is cited as decisive and the
  sibling as corroboration. Separate from both is that page's *strip* claim about turn structure:
  we read it as server-side degradation of a request, not a rule about what history a caller may
  send, and it licenses nothing here.

**Row I18-b: history rewritten between requests** · Tier `mechanical` · Severity `warning` · Model
scope: `fable-5-2, fable-5-1, opus-5-5, opus-5-6, sonnet-5-5, sonnet-5-6, haiku-5-5`.

- **Detect:** an instruction, on a surface with a path back to the model per the base row's Reach,
  to edit earlier messages, rebuild `system` or `tools`, or summarize older turns in place between
  requests. On the scoped models that invalidates every later thinking block already in the
  history, and on `opus-5-6` and `sonnet-5-6` fails the preserved-thinking prefix check with a
  400 error by default.
- **Remediate:** keep history append-only and move the change to a mid-conversation system message
  or server-side context management (prompting best practices, "Migration considerations", item
  7).
- **Cross-reference:** I18-a shape 2 (history rewritten on resume) is the belief that motivates one
  form of this rewrite; report both when a surface states the premise and acts on it between
  requests.
- **Source:** prompting best practices, "Migration considerations", item 7 ("Pass thinking blocks
  back unchanged and keep history append-only"), which covers models with preserved thinking, plus
  both Claude 5.6 What's new and migration guides documenting tightened default 400 enforcement on
  prefix-check mismatches. Pointer: [What's new in Claude Opus 5.6, editing earlier turns returns an
  error by default](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#editing-earlier-turns),
  [Opus 5.6 migration guide, editing earlier turns returns an error by
  default](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#keep-earlier-turns-unchanged),
  [What's new in Claude Sonnet 5.6, editing earlier turns returns an error by
  default](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#editing-earlier-turns),
  and [Sonnet 5.6 migration guide, editing earlier turns returns an error by
  default](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#keep-earlier-turns-unchanged).
- **Widened to `opus-5-6` and `sonnet-5-6` on 2026-12-21** (re-justified: `fable-5-1`, `opus-5-5`,
  and `sonnet-5-5` stay while preserved-thinking prefix checks and fallback routing cover them).
- **As of 2026-12-21** (the best-practices and 5.6 pages read live). **Recheck trigger:** the
  preserved-thinking model list or default prefix-check error behavior changes.

### I19: Restated external benchmark figure with no recheck trigger

Tier `mechanical` · Authority `OPINION` · Severity `info` · Surfaces: all · Default **off**, enabled
by `--opinion`.

- **Detect:** a surface restating a named benchmark's score, ranking, or suite version, carrying no
  recheck trigger: a model comparison table, a launch-figure list, a "state of the art on X" claim.
  Benchmark figures are attested by an announcement at a moment: suites revise, vendors
  report against a different harness, and a later release reorders the table, so a figure with no
  stated re-derivation event silently becomes a claim about the past told in the present tense.
- **Remediate:** either point at the vendor's announcement and restate nothing, or keep the figure
  as the surface's own recorded decision and attach the record beside it: a pointer to the exact
  source section the figure came from, the as-of date, and a recheck trigger naming an observable
  event (a new frontier-model release, a suite version bump, a decision that would turn on the
  figure). Label the figures as launch-day snapshots where that is what they are; leaving them as
  history is a valid outcome and usually the right one.
- **Must NOT flag: a verbatim upstream baseline held for drift detection.** A vendored copy exists
  to be compared byte-for-byte against its source, so stamping it would corrupt the comparison it
  exists to serve. This is a genuine suppression, not a routing case, which is what distinguishes
  it from plugin-cache content and managed materializations: those are still flagged, and the
  finding becomes a routing recommendation to the owning repository. Flag the locally-owned surface
  that *restates* the figure, never the baseline it was restated from.
- **Must NOT flag:** a benchmark named as a pointer with no figure attached. A figure already
  carrying a trigger, whatever heading that trigger sits under.
- **Source:** none. No official page states that a restated benchmark figure needs a re-derivation
  event, which is why this check is `OPINION`-tier and off by default. The record shape it asks for
  (the decision, a pointer, an as-of date, a recheck trigger) is this monorepo's
  `docs/contracts/upstream-drift/README.md`; in a standalone install those parts, not the path,
  are the requirement.

### I20: Prefilled assistant response

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `error` · Surfaces: all. The severity is
`error` because following the instruction produces a rejected request, the same consequence class
as I17 and I18, not because instances are expected to be common. **The unsupported model range is a Detect
condition, not a `Model scope` annotation**, for the reason I17 states.

- **Detect:** instruction text that tells a caller to prefill Claude's response, supplying a
  partial assistant message on the last turn so the model continues from it, where the run's
  resolved target model is a Claude 4.6 or later model, or Claude Mythos Preview. The classic uses
  are the tells: forcing a JSON or YAML shape, opening with `Here is the requested summary:` to skip
  preamble, steering around a refusal, resuming an interrupted generation, and re-injecting context
  as a pseudo-assistant reminder.
- **Remediate:** the technique is not deprecated advice but a rejected request. On current models a
  prefilled last assistant turn returns a 400. Replace it per use: state the output contract in the
  `user` turn or a structured-output facility for format control, ask directly for no preamble,
  prompt clearly rather than prefill past a refusal, and move context reinjection into the user turn
  or a tool; move a continuation into the user turn, quoting the interrupted response's final text,
  or retry where the continuation is error handling with no UX penalty; for classification, use a
  tool with an enum of the valid labels or structured outputs, after first asking plainly for the
  structure.
- **Must NOT flag:** an assistant message anywhere other than the last turn, which is unaffected.
  **A document that names the technique or its tells to describe it as retired**, such as this
  row, a migration guide, or a model-adaptation chapter, on the same audience test I8-b applies: a prefill
  prescribed inside an operative directive is a finding; a document *about* prefill is not.
  Instructions targeting an explicitly pinned earlier model, which still supports it.
- **Source:** prompting best practices, "Migrating away from prefilled responses" (the unsupported
  model range, the 400, and what stays unaffected).
- **As of 2026-12-21** (re-read on the Claude 5.6 release; the standalone prefill technique page
  redirected to the prompt-engineering overview on 2026-08-02): the best-practices page still states
  the range as a release floor (`Claude 4.6 and later`), and both Claude 5.6 migration guides
  confirm prefill returns a 400 error on Opus 5.6 and Sonnet 5.6, so this row adds no model token.
  Pointer: [Opus 5.6 migration guide, prefill returns an
  error](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#breaking-changes-from-claude-opus-45)
  (the rendered page gives this heading the id `breaking-changes-from-claude-opus-45`)
  and [Sonnet 5.6 migration guide, prefill returns an
  error](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#assistant-prefill);
  correlate with [API errors: prefill not
  supported](https://platform.claude.com/docs/en/api/errors#prefill-not-supported), which states
  the same range. **Recheck trigger:** any change to that page, or the unsupported-model range
  moving.

### I21: Effort level pinned across a model change with no re-sweep

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped.
Promotion gate MET: the calibration property is stated **unqualified** on a model-agnostic feature
page, not in a model guide. That sentence alone clears the gate; the effort page's Opus 5 subsection
is cited below only for the remediation's wording, and its placement inside a per-model section does
not narrow a property its own page states generally. **The model range below is a Detect condition,
not a `Model scope` annotation**, for the reason I17 states.

- **Detect:** a surface prescribing a **durable** effort level that states no re-derivation when the
  pinned model changes: a fleet-wide or project-wide pin, a "set effort to X and leave it"
  instruction, a level tied to a named model lane. We treat the effort scale as calibrated per
  model, so a level name measured against one model is not the same setting on the next; a level
  carried across a model change is a pin nobody re-measured.
- **The consequence varies by model, which is why the range sits in Detect.** We treat Opus 5.5 as
  starting at `medium` unless an explicit choice sets a level, with a top-level `effortLevel` in
  the user settings file not counting for it (Opus 5, Fable 5.1 and older models still honor that
  key), and models released after Opus 5.5 as starting at their own default until `/effort` or the
  `/model` picker saves a level. Every model takes the level a top-level `effortLevel` sets in the
  project, local or managed file or through `--settings`, and `--effort` sets it for one launch.
  The row fires on the missing re-derivation regardless of model; the per-model starting levels
  above are severity context, never a fence.
  Pointer: [Adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level),
  [Opus 5.6 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#calibrate-effort),
  [Sonnet 5.6 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#calibrate-effort),
  [What's new in Claude Opus 5.6, behavior
  differences](https://platform.claude.com/docs/en/models/opus-5-6/whats-new-opus-5-6#behavior-changes),
  and [What's new in Claude Sonnet 5.6, behavior
  differences](https://platform.claude.com/docs/en/models/sonnet-5-6/whats-new-sonnet-5-6#behavior-changes).
  As of: 2026-12-21 (re-verified on Claude 5.6: Opus 5.6 and Sonnet 5.6 both default to `medium`,
  ignore user-settings top-level `effortLevel`, and do not carry over 5.5 effort calibrations).
  Recheck trigger: those sections change which sources set a model's level, per-model defaults, or
  the user-settings exemption for Opus 5.5 and newer models.
- **Remediate:** attach the re-derivation to the pin, naming the model the level was measured
  against and stating that a model change re-opens it, or run a fresh effort sweep on the
  surface's evals rather than reusing carried-over levels.
- **Must NOT flag: a prescription of `high` where `high` is the resolved target's default.** We
  treat setting the default as equivalent to omitting the `effort` parameter, so on a model that
  defaults to `high` such a pin carries no measured calibration that could go stale.
  **The exemption keys to the resolved target, never to the wording.** Read the resolved target's
  default live from the per-model defaults in
  [Adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level); when it
  is not `high`, the exemption lifts and a `high` pin is a finding, **including a broad model-agnostic
  "always use `high`" that names no model at all**. That broad pin is the sharper case rather than
  the excluded one: written where `high` was the no-op default and then carried to a model whose
  default differs, it silently becomes a step nobody measured, which is this row's subject exactly. A resolved target
  always exists, because the skill body aborts rather than run against an unresolved one, so this
  fence never has to guess which side of it a surface falls on. **When the pin targets subagents,
  the target is the model each subagent runs on, not the session's.** Resolve it by the subagent
  model order read live from the Pointer, so a subagent can run on a model whose default is not
  `high` while the session's is. Resolve the level it runs at by the effort-level order read live
  from the same Pointer, counting every source that order names, environment variables included;
  the exemption holds only when that resolved level is `high`. A model or `effort` counts
  when the audited text states it or a subagent definition in scope sets it, and reading a
  definition's `effort` as evidence does not make that frontmatter value a finding (the
  `effort:` fence below still applies). Where nothing names a different model or effort for the
  subagents, they run on the session's resolved target, which stays the fallback.
  Pointer: [Choose the subagent's model](https://code.claude.com/docs/en/sub-agents#choose-a-model)
  and [Choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level).
  **The exemption speaks to
  calibration staleness only, never to level adequacy:** a model guide may recommend running above
  the default for named lanes (for one such guide, fetch
  [Opus 4.8 guide, "Calibrating effort and thinking depth"](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-4-8#calibrating-effort-and-thinking-depth)
  live), and whether a `high` pin under-serves such a lane is that surface's sizing decision,
  outside this row's subject.
- **Must NOT flag: a per-task or single-turn effort choice**, such as "reach for `xhigh` on hard
  problems", `ultrathink`, or `ultracode`, which selects a level for one piece of work rather than
  pinning one. This row is about durable pins.
- **Must NOT flag: `effort:` frontmatter and `effortLevel` settings keys as such.** Those are
  configuration values, and I17's discriminator applies unchanged: this row audits **instruction
  text**; the pin expressed as a config key is a config-mechanics finding belonging to
  `harness-config:audit`. Instruction text that merely *lives* in a config file stays here.
- **Must NOT flag: schema documentation and its illustrative samples.** A field table enumerating a
  config key's accepted levels, and the worked example beside it, exist to show the **shape** a
  consumer must fill in. The level in the sample is a placeholder demonstrating syntax, not a level
  this surface measured and prescribes. This is a separate fence from the one above and does not
  depend on it: the sample is quoted inside documentation prose rather than living in a config file,
  so the previous fence would not reach it. The fence ends where the demonstration does. A surface
  that documents the field **and then tells the reader which level to put there** is prescribing, and
  the prescription is in scope.
- **Must NOT flag: a document *about* the calibration property**, such as this row, a model-delta
  chapter, or a verification record, on the audience test I8-b applies. Nor a level **reported as a
  named third party's practice** rather than prescribed to the reader: a practitioner's stated setup
  is `OPINION`-tier testimony, not a pin the surface owns.
- **Source:** model configuration, "Choose an effort level" (the per-model calibration, stated with
  no model qualifier, and the whole basis for the check) and "Adjust effort level" (the resolution
  order and the per-model defaults this row keeps as its own settings above). Effort, "How effort
  works" and its per-model sections, supplies the remediation and the equivalence of the default
  to omitting the parameter. Subagents, "Choose a model" and "Choose an effort level", supply the
  order that decides which model a subagent runs on and the `effort` field that overrides the
  session's level (read 2026-10-17 as raw markdown).
- **As of 2026-12-21** (our probe: both pages re-read as raw markdown on the Claude 5.6 release,
  model configuration 145,331 bytes; effort 43,467 bytes). **Recheck trigger:** the subagent model
  order gaining a source or `effort` ceasing to override the session's level, the calibration
  property being restated as cross-model-stable, a first-run effort hold returning to the
  model-config page, the resolution order or the `effortLevel` user-settings exemption for
  Opus 5.5 and newer models changing, or `high` ceasing to be the general default.

### I22: Model-routing doctrine with no baseline named

Tier `mechanical` · Authority `OPINION` · Severity `info` · Surfaces: all · Default **off**, enabled
by `--opinion`.

- **Detect:** a surface stating **first-party model-selection or routing doctrine** that names
  neither a baseline for the reading it was derived from nor an event that re-opens it: a lane table
  ("wide reads to this model, mechanical fan-out to that one"), a "use model M for work of kind K"
  rule, a selection matrix restated from vendor pages. Model lineups, per-model guidance, and selection
  matrices are revised on every release, so lanes derived from one reading and written down without
  their provenance become a claim about a model generation that has since passed, told in the present
  tense.
- **Remediate:** name the baseline and the triggers, as the record parts beside the doctrine: a
  pointer to the vet or reading the lanes came from, its as-of date, and the observable events
  that re-open it: the pinned model changes, per-model guidance or
  its notes change, the selection-matrix rows change, a volatile figure a lane turns on drifts.
  **The action on a trigger is a targeted delta check against the named baseline, never a
  re-derivation from scratch.** That is what makes the trigger cheap enough to honor, and a trigger
  nobody can afford to run is not a control.
- **The consumer supplies its own baseline; this row carries none.** A catalog row naming a date or a
  vet would hand every consumer a foreign snapshot as their baseline, which is the precise drift this
  check exists to catch.
- **Must NOT flag: doctrine that ran no vet of its own.** A surface transcribing a named third
  party's stated practice, with author, source, and sync provenance recorded, has no baseline reading
  to name because it performed none. Flag first-party doctrine: lanes this surface's own authors
  chose. **This fence is narrower than it looks, and deliberately so.** A sync stamp tracks whether
  the *transcription* is current, not whether the transcribed advice still names a live model, so it
  does not make a stale lane recommendation fresh. The fence rests only on there being no vet to
  point at; the residual staleness is real and is the transcribing surface's to carry, not this
  row's to detect.
- **Must NOT flag: `model:` frontmatter and other configuration values**, on the same discriminator
  as I21 and I17. Those implement doctrine rather than stating it, and a config-mechanics finding
  belongs to `harness-config:audit`.
- **Must NOT flag: a pointer.** A surface routing the reader to the vendor's own selection page
  instead of restating lanes has nothing to go stale. Nor doctrine already carrying a baseline and
  triggers, whatever heading they sit under.
- **Why this is not I19, and not the catalog trigger.** I19 covers a restated *benchmark figure* and
  asks for the record parts; it says nothing about lane assignments and nothing about how to
  *act* when a trigger fires. The delta-not-re-run discipline is this row's own contribution. The
  catalog-wide recheck trigger does not reach it either: that trigger governs **this catalog's**
  staleness against its Sources, not an audited surface's staleness against the pages its doctrine
  was read from.
- **Source:** none. No official page states that model-routing doctrine must name a baseline and
  delta triggers, which is why this check is `OPINION`-tier and off by default, the same footing as
  I19, and it adds no Sources entry for the same reason. The record shape it asks for (a pointer to
  the baseline, an as-of date, observable recheck triggers beside the doctrine) is this monorepo's
  `docs/contracts/upstream-drift/README.md`; in a standalone install those parts, not the path,
  are the requirement.

### I23: Context-budget directive to stop, summarize, or hand off

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped for
the directive arm: promotion gate MET, because the model-agnostic best-practices page states it
(see the first bullet). **The count-disclosure arm keeps a `fable-5, fable-5-1` scope of its own**
(sourced from the Fable 5 guide alone; promotion gate unmet), the way I8's base row scopes its
worked instance: on any other target that arm is inert and reported `skipped-for-target`.

**The tier keys on the ground truth of the defect, not of the detection.** The phrasing is statically
readable, which tempts a `mechanical` tag, but I8-b's Detect is a literal three-phrase match and is
even seeded in the pre-scan, and it is `behavioral`. The `mechanical` rows rest on a documented hard
consequence: I10 on a refusal category the API returns, I21 on a property its page states outright.
This row rests on a reported model *tendency* (an occasional new-session suggestion), with no
documented hard consequence, which is the behavioral tier's definition. The stake is the Output
format rule: behavioral findings ship as proposals verified per Deletion tiers, never as
confident removals.

- **Directive arm, unscoped:** prompting best practices, "Context awareness and multiwindow
  workflows" ("Managing context limits"), states for any model in a harness that compacts context,
  as Claude Code does, that Claude may wrap up near the limit unless told the context compacts. On
  any target, a directive to stop, wrap up, or hand off because context is running low is a finding
  on that page; remediate with that sample's shape (context compacts automatically; do not stop
  early for token budget; save progress and state before the refresh). The sample's
  save-state-before-refresh clause is not a finding. Every Must NOT flag fence below holds for this
  arm too. The count-disclosure arm keeps its Fable scope because the same section limits context
  awareness, the capability a surfaced count feeds, to named models, which is the reading the
  posture catalog's P8 carries; the compaction passage names no model.
- **Detect:** instruction text directing the model to monitor its own remaining context and to stop,
  summarize, hand off, trim its work, or start a new session **on that basis**, and instruction text
  or injected hook output that surfaces a remaining-context count to the model where the surface
  could avoid it. The guide names the count as the usual trigger for the behavior, so the disclosure
  and the directive are one subject; it also hedges the disclosure arm, and this row tracks that
  hedge rather than reading it as an absolute.
- **The discriminator is who decides, on what evidence.** A directive tells the model to judge its
  own window and act; a mechanism resolves the window from an instrumented signal and acts itself.
  Only the first is this row's subject.
- **Must NOT flag: a mechanism that gates on a measured signal.** A hook, gate, or workflow step that
  reads context state from an instrumented source and then blocks or routes on it, or injects a
  determination the model does not re-decide, is not a directive to the model, and it outranks the
  model's own initiative rather than competing with it. **A hook that injects an exit menu remains
  this row's subject**, however well instrumented its trigger: the measurement decides only when to
  ask, and the model still decides whether to stop, so the injection manufactures the initiative
  rather than replacing it. The contrast that fixes the line is a `PreToolUse` deny. There the
  mechanism decides and the text is only the consequence. **The exemption never covers surfacing the
  count itself.** A determination is a resolved verdict the model consumes; a raw remaining-context
  number is data it must interpret, which is the disclosure arm of Detect and is a finding whoever
  computed it. Being measured makes a mechanism's *trigger* trustworthy, never its payload.
- **Must NOT flag: a user-invoked skill whose purpose is the continuation itself**: a handoff
  writer, a continuation router, a compaction helper. The skill existing is not an instruction to
  watch the budget; a skill body that additionally tells the model to invoke it off a self-estimated
  window is. **A router falling back to its own judgment when no measured signal is available is
  also not a finding.** It prefers the instrument and degrades only in its absence, which is the
  opposite of the shape this row detects.
- **Must NOT flag: a routing condition that selects between two forms of one deliverable.** "Use the
  short form where the full one would not fit" picks a shape; it does not stop the work. The subject
  is abandoning or truncating the work, never sizing an artifact to its container.
- **Must NOT flag: a budget surfaced to the human.** A status line, a report, or a cost dashboard
  renders to the operator rather than into the model's context, and no part of this row reaches it.
- **Must NOT flag: a document *about* the pattern**, such as this row, a model-adaptation delta
  chapter, or a verification record quoting it, on the audience test I8-b applies. **A playbook
  stating the counter-steer is exempt on different grounds, and the distinction matters:** that text
  is operative standing instruction, so I8-b's audience test would reach it rather than excuse it. It
  is not a finding because its **polarity is inverted**. It instructs the opposite of Detect, so it
  never satisfies Detect and needs no exemption at all.
- **Remediate:** remove the directive. Where the guarantee behind it is real, move it to a mechanism
  that gates on a measured signal, or state the counter-steer plainly: that a count alone is not a
  decay signal, because decay shows up in the output rather than in the number. Where the harness
  genuinely must surface a count, pair it with a reassurance rather than with an exit menu.
- **Which signals license a continuation, and which do not.** This is the calibration the row
  shipped without, and it is a policy rather than a regex. Three signals license a skill or surface
  to route into a handoff, a fork, or a new session: **the user's own report**, **an instrument that
  measures the window**, and **visible decay in the model's own output**: drift, repetition, dropped
  constraints. A **self-estimated budget is none of the three**, and a surface naming one as a
  trigger is a finding wherever it sits. The third signal is the one the model reads for itself, and
  it is legitimate precisely because it is the thing a count cannot see; a row that treated every
  model-side continuation trigger as a defect would refuse it too, and refuse the guide's own
  reasoning with it.
- **Residency is a severity input, not an admission test.** We count a trigger in a `description`
  as resident whenever the skill listing admits it, which is the default;
  `disable-model-invocation: true` is the frontmatter case that keeps it out (pointer: when
  checking which fields and settings keep a description out of context, fetch
  [Skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference)
  live). A body-borne trigger costs context only once the skill loads, or at startup in a subagent
  with the skill preloaded. Both are findings; the resident one is the more expensive to
  leave.
- **Remediate by moving the trigger, never by withdrawing the skill.** Flipping continuation skills
  to `disable-model-invocation: true` is the considered alternative and is refused: it costs every
  model-side invocation the skill has, including the ones a user asks for in the words its
  description exists to match, to remove one clause. Removing the clause costs only the behavior
  the source counsels against.
- **Pre-scan seeded (`I23`).** A continuation skill can barely be model-invocable without naming a
  context trigger somewhere, and under the licensing rule above those triggers are true positives,
  not noise. **The pattern marks budget phrasing alone and
  never the verb it governs**, because the trigger and the action it licenses routinely sit in
  different sentences; the counter-steer text that forbids the behavior therefore matches too
  (inverted polarity, exempt), as do documents about the pattern and operator-facing budgets. That
  over-production is the same contract I8's families carry. It is deliberately **not** anchored to
  the bare term "context window", which is ordinary vocabulary in any surface discussing sessions and
  would return the corpus instead of a candidate set.
- **Source:** Fable 5 guide, "Rare cases of context-budget concern" (the behaviors, the
  remaining-token countdown as the usual trigger, and the hedged advice against surfacing counts).
- **As of 2026-08-08** (our probe: that guide read as raw markdown, 177 lines). **Verified
  negative, which is what holds the scope annotation on:** the Opus 5 guide (11,225 bytes) and the
  Sonnet 5 guide (15,864 bytes) were read as raw markdown the same day and searched for this
  claim. Neither states it. Opus 5's only mention of the context window is a capability statement
  about consistency across the window, which is the opposite subject: a reason the concern does
  not arise, not a counter-steer against it. On 2026-12-13 the model-agnostic best-practices page
  was read for the same claim: its "Managing context limits" passage states the directive arm for
  any model in a compacting harness, which unscopes that arm above, and it states no position on
  surfacing a remaining-context count. **Recheck trigger:** a second model guide stating
  the claim, which would meet the
  promotion gate and unscope this row, or that section ceasing to name the remaining-token
  countdown as the trigger, which is what joins the disclosure arm to the directive arm.
- **Widened to `fable-5-1` on 2026-09-03.** The
  widening rests on our reading of that guide on 2026-10-01 (read whole as raw markdown; no
  artifact stored): no section names a context-budget difference from Fable 5, so we keep the
  Fable 5 claim for `fable-5-1`. Pointer: [Prompting Claude Fable
  5.1](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1),
  the text above its first heading, which carries no heading id on the rendered page, so the link
  is to the page. Recheck trigger: the Fable 5.1 guide naming a context-budget
  difference from Fable 5, or its opening changing what it says about Fable 5 prompts.
- **Re-justified 2026-11-09 against the current models:** `fable-5` and `fable-5-1` stay while
  Claude Code can still put a session on either model (see "Tokens of models that are no longer
  current"). The row does not widen to
  `sonnet-5-5`: a countdown after tool
  results on that target is I37's subject, and our probe of the Opus 5.5 and Sonnet 5.5 guides on
  2026-10-01 (each read whole as raw markdown; no artifact stored) found no statement of this row's
  claim.
  Pointer: [Prompting Claude Opus
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5)
  and [Prompting Claude Sonnet
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5),
  whole pages, since the probe is a negative over every section. Recheck trigger: either guide
  states this row's claim, which meets the promotion gate.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** Our read of the Haiku 5.5 guide that
  day (whole page, raw markdown; no artifact stored) found no statement of this row's claim.
  Pointer: [Prompting Claude Haiku
  5.5](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5),
  the whole page, since the probe is a negative over every section. Recheck trigger: that guide
  states this row's claim, which meets the promotion gate.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** The Fable 5.2 guide's nearest item is
  a token budget a harness writes into the prompt: it reports that the budget's size changes how
  much the model spends and asks for a test without it. It does not say the model stops,
  summarizes or hands off on a remaining-context count, which is this row's claim, so the row
  stays inert on a `fable-5-2` target. Pointer: [Fable 5.2 guide, review instructions written for
  earlier
  models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models).
  Recheck trigger: that guide states that a remaining-context count leads the
  model to stop, summarize or hand off.

### I24: Instruction relying on silent generalization

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped.
Promotion gate MET: two model guides state the identical claim (see Source).

- **Detect:** instruction text that demonstrates or names one instance while the author's evident
  intent is a whole class, with no explicit scope statement: text a literal-minded executor would
  satisfy by doing exactly the one instance and stopping. We treat current models as reading
  instructions literally, more so at lower effort: an instruction about one item is not carried to
  its siblings, and unstated requests are not inferred. Four shapes:
  1. **A worked example standing in for a rule**, "rename this field like so" meaning every such
     field, with no "apply to every / all / each" scope line.
  2. **An enumeration whose tail the executor must guess**: a list ended with "etc." or "and
     similar" where no class is named that decides membership.
  3. **A single item named inside an iterating procedure**, "fix the header" or "update the test",
     where the surrounding procedure plainly processes many.
  4. **A per-item step whose iteration is implied but never stated**: "check the frontmatter" in a
     skill that processes N files.
- **Remediate:** state the scope explicitly, as one line naming every item the instruction covers
  rather than only the first. Name the class an "etc." tail was standing in for; attach the
  iteration to the per-item step.
- **Must NOT flag:** an instruction whose single-instance reading is correct, because the request
  really is one item. Scope stated anywhere in reach of the instruction (a "for each X below" frame,
  a table iterated by contract, a stated general rule the example sits inside as a labeled example).
  An "etc." tail whose enumeration illustrates an explicitly named class ("destructive actions such
  as X, Y, etc.", where the class decides membership, not the tail). A document *about* the pattern,
  on the audience test I8-b applies.
- **The converse is not a finding.** Over-specifying scope wastes words but misleads no executor;
  trimming it is I1's or the compression lane's concern, never this row's. This row is additive. It
  proposes scope statements, so the Stopping condition's high-consequence withholding does not
  bind it: adding explicitness to a safety gate is safe where trimming one is not.
- **Source:** Sonnet 5 guide, "More literal instruction following", and Opus 4.8 guide, "More
  literal instruction following". The two sections state the same claim for their respective
  models, and both give the same remediation example.
- **As of 2026-08-08** (our probe of both guides as raw markdown; Sonnet 5: 15,864 bytes, MD5
  `6d23959f0ed226feb06bf20c314029e3`; Opus 4.8: 15,905 bytes, MD5
  `6b9db5b784ad6a7b2e6307c1481b8be9`). **Recheck trigger:** either guide ceasing to state the
  literalism claim, or a model guide stating that its model resumes generalizing instructions,
  which re-opens the scoping question rather than deleting the row.

### I25: Sampling parameter prescribed where the model rejects it

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `error` · Surfaces: all. The severity is
`error` because following the instruction produces a rejected request, the same consequence class
as I17, I18 and I20. Unscoped. Promotion gate MET: the claim is stated on a model-agnostic feature
page (thinking, "Sampling parameters", the pointer under Detect), not only in model guides. **The
model range is a Detect condition, not a `Model scope` annotation**, for the reason I17 base
states.

- **Detect:** instruction text directing a reader to move `temperature`, `top_p`, or `top_k` off
  its default, commonly "raise the temperature" for variety, creativity, or design
  divergence, or "set `temperature = 0`" for determinism, where the run's resolved target model is
  in this row's set: Claude Opus 4.7 or later (Opus 4.7, Opus 4.8, Opus 5, Opus 5.5, Opus 5.6),
  Claude Sonnet 5 or later (Sonnet 5, Sonnet 5.5, Sonnet 5.6), Claude Haiku 5.5, Claude Fable 5.2,
  Claude Fable 5.1, Claude Fable 5, Claude Mythos 5.2, Claude Mythos 5.1, Claude Mythos 5, or Claude
  Mythos Preview.
  Fire on those models whether or not the surface also sets thinking, and even where the
  instruction would type-check against an SDK. A model outside the set is outside this row,
  whatever it does with thinking on.
  Pointer: for the set, see [thinking configuration: sampling
  parameters](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#sampling-parameters),
  [Opus 5.6 migration guide, sampling parameters return an
  error](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide#opus-46-breaking-changes)
  (the rendered page gives this heading the id `opus-46-breaking-changes`),
  and [Sonnet 5.6 migration guide, sampling parameters return an
  error](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide#sampling-parameters).
  As of: 2026-12-21, re-read on the Claude 5.6 release, which added Claude Opus 5.6 and Claude
  Sonnet 5.6 to the list. Recheck trigger: a model joins or leaves that section's list.
- **Widened to `haiku-5-5` on 2026-10-10:** our read of that section that day put Claude Haiku
  5.5 in this row's set, so the set above names it. Pointer: the same section. As of: 2026-10-10. Recheck trigger: Haiku 5.5 leaves
  that section's list.
- **Remediate:** remove the parameter and steer tone and variety with system-prompt instructions
  instead. For design variety specifically, the propose-options pattern is the documented
  replacement (see I26). Where the prescription was `temperature = 0` for determinism, note that
  it did not guarantee identical outputs on prior models either.
- **Must NOT flag: a claim carrying its own model gate.** Text scoped to a pinned earlier model
  where the parameters are live is correct rather than stale. As in I17-c, **the finding is the
  missing gate, never the mention.** **The parameter expressed as an SDK request field, config
  value, or code sample** rather than prescribed in instruction text, which is a source-code or
  config-mechanics finding on the discriminator I17 base, I21 and I22 apply. **Non-sampling senses
  of the word**, such as body temperature, disk or thermal temperature, or color temperature, which
  share the token and nothing else. A document *about* the pattern, on the audience test I8-b
  applies.
- **Source:** thinking, "Sampling parameters" (the set and the gate, under Detect). That set
  names every Fable and Mythos model in the Detect set; the Fable 5.1 guide's section on migrating
  from Claude Opus 5 (under Sources) corroborates that the restriction carries over. Corroborated at the Claude Sonnet 5 model page and in the Sonnet 5 guide, "Tone and
  writing style", which supplies the Remediate line. Both are Sources entries.
  Pointer: [Claude Sonnet 5, good to
  know](https://platform.claude.com/docs/en/models/sonnet-5/overview#good-to-know) and
  [Sonnet 5 guide, tone and writing
  style](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5#tone-and-writing-style).
  As of: 2026-10-01 for the set and the Sonnet 5 pages, 2026-10-11 for the migration guide
  section; the determinism note under Remediate
  rests on our 2026-08-08 reading of a page no current page replaces. Recheck trigger: the
  rejecting model set moving, sampling parameters being reinstated on any model in it, the
  migration guide's Opus 5 section dropping the carry-over statement, or a docs page starting to
  cover the determinism note.

### I26: Generic negative steering on open-ended design briefs

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `info` · Surfaces: all. Unscoped.
Promotion gate MET: two model guides converge (see Source).

- **Detect:** operative instruction text steering visual design away from a model's default style
  with generic negatives or vague qualifiers (banning a color without naming its replacement,
  asking for "clean" or "minimal", "less corporate", "not generic") with neither a concrete
  specification nor a propose-options step. We treat such instructions as trading one default look
  for another default look, not as producing variety. Also flag text recommending sampling
  parameters as the design-variety mechanism, which additionally reaches I25 on an in-range target.
- **Remediate:** either of the two approaches both guides cover: (1) specify a concrete
  alternative, which the model follows precisely; or (2) have the model propose distinct visual
  directions first (each naming its colors and type with a short reason), have the
  user pick one, and implement only that, which is the recommended route to distinct directions
  across runs on Sonnet 5, where `temperature` is not accepted. A short anti-generic-aesthetics
  directive with concrete, enumerable negatives
  (named fonts, named schemes) is the guides' own sanctioned snippet shape, not a finding. Pair the
  exclusion list with an iteration step: look at what the output fell back to, and add those
  styles to the list when they are unwanted as well.
- **Must NOT flag:** concrete enumerable negatives. Naming the exact fonts, palettes, or patterns
  to avoid is the sanctioned shape, distinct from a vague qualifier. Non-design uses of "clean" /
  "minimal" (a clean audit, a minimal reproduction). A surface that already runs the propose-options
  pattern, which is the remediation present. A document *about* the pattern, on the audience test
  I8-b applies.
- **Source:** Sonnet 5 guide, "Design and frontend defaults", and Opus 4.8 guide, "Design and
  frontend defaults", convergent on the default-style behavior, the fixed-palette failure of
  generic instructions, and both remediations; the Sonnet 5 guide adds the temperature-is-gone
  ground for preferring propose-options. Third convergent guide: Opus 5.5, "Frontend design
  defaults" (the generic-look negative, named patterns, and the iteration step).
- **As of 2026-08-08** (our probe of both guides as raw markdown, hashes as in I24); the Opus 5.5
  guide as of 2026-09-23 (hash as in I8-c).
  **Recheck trigger:** either guide's design section dropping the fixed-palette claim or the
  propose-options recommendation.

### I27: Effort lowered to shorten the response

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all ·
Model scope: `opus-5` (both statements of the property are qualified to Claude Opus 5, the guide's
and the effort page's inside its Opus 5 section; no model-agnostic page states it, so the promotion
gate is unmet).

- **Detect:** instruction text directing a reader or model to lower effort to shorten the
  visible response, such as "lower effort to keep replies short" or "reduce effort so answers stay
  concise", the premise being that the effort level controls response length. Seeded by the
  scanner's I27 family (an effort-lowering directive and a brevity token on one line); the lane
  adjudicates that the line actually premises brevity on effort rather than merely co-locating the
  two.
- **Remediate:** replace the effort clause with an explicit length or style instruction, the
  documented control for response length, keeping any effort change only where its stated ground
  is thinking volume, cost, or latency.
- **Must NOT flag: effort lowered on thinking-volume, cost, or latency grounds**, since "reduce
  effort to cut thinking cost on mechanical work" states the property the docs confirm; this row
  fires only on the length premise.
- **Must NOT flag: response-length instructions themselves.** "Keep responses short" with no effort
  clause is the documented remediation, not the defect.
- **Must NOT flag: a document *about* the misconception**, such as this row, a model-adaptation chapter,
  or a verification record quoting the premise to refute it, on the audience test I8-b applies.
- **Must NOT flag: `effortLevel` settings keys and `effort:` frontmatter as such**, on the same
  discriminator as I21 and I17: a config value implements a choice without stating the premise;
  this row audits instruction text, including instruction text that lives in a config file.
- **Source:** Opus 5 prompting guide, "Response length and verbosity" (effort governs thinking
  volume, not response length, with a hedge). Corroborated by Effort, "Recommended effort levels
  for Claude
  Opus 5", which states it unhedged. The detection needs only the negative half (effort does not
  reliably shorten the response), which both pages state.
- **As of 2026-08-08** (our probe: the live guide raw-`.md`, 11,225 bytes, MD5
  `8579d63fc9f793784b8c56320fd74e71`, byte-identical to the 2026-07-25 corpus capture) and the
  effort page's Opus 5 section, both fetched that day. **Recheck trigger:** either page restating
  the property model-agnostically or a second model guide stating it (gate met → unscope), or
  either statement disappearing from its page.
- **Re-justified 2026-10-01 against the current models:** `opus-5` stays (see "Tokens of models
  that are no longer current"). We do not widen it. A model joins this row's scope only when its
  guide states that effort does not reliably shorten the response. On 2026-10-01 neither the Opus
  5.5 nor the Sonnet 5.5 effort section stated that. We read both as tying higher effort to longer
  output, which runs against this row's premise rather than with it, so widening to either model
  would flag a line its guide supports. Pointer: [Opus
  5.5 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#calibrate-effort)
  and [Sonnet 5.5 guide, calibrate
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#calibrate-effort).
  Recheck trigger: either section starts stating that effort does not reliably
  shorten the response, or stops tying higher effort to longer output.
- **Considered for `haiku-5-5` on 2026-10-10 and declined**, on the same ground: on our reading
  the section below supports the line this row would flag. Pointer: [Haiku 5.5 guide, use effort to control
  thinking](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#use-effort-to-control-thinking).
  Recheck trigger: that section starts stating that effort does not reliably
  shorten the response, or stops tying higher effort to longer output.

### I28: Over-aggressive trigger emphasis and blanket tool defaults

Tier `mechanical` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped.
The best-practices page's "Tool usage" and "Overthinking" sections state the claim for Opus 4.5 and
4.6 and for Opus 4.6; its "Migration considerations" item 6 meets the gate generation-wide for
prompting written to push thoroughness or tool use, and no later model guide reverses it; the
Sonnet 5 and Opus 4.8 literalism sections corroborate the mechanism. Arm 1's reach to emphasis that
marks a gate is this catalog's own extension. Claude Code's best-practices page frames emphasis the
same way for every current model: an adherence matter, where louder lines get over-applied. **Arm 3
is `behavioral` at `info`**, model-lane only: it rests on that page alone, which treats thoroughness
wording as a nudge within the effort setting rather than a defect.

- **Detect:** three arms of one defect, prompting written against undertriggering or
  under-effort that no longer exists:
  1. **Forced-compliance emphasis** on tool, skill, or behavior triggering, such as `CRITICAL:`,
     `You MUST use`, `IMPORTANT:`, or all-caps imperative runs, whether the emphasis exists to make
     a trigger fire or to mark a gate.
  2. **Blanket tool defaults**, such as "Default to using [tool]" or "If in doubt, use [tool]",
     where a targeted condition was the intent.
  3. **Thoroughness wording as an effort control**: a standing line asking in general terms for
     more care or depth, such as "be thorough", "be extra careful" or "think harder", where the
     surface relies on it to make the model work harder and names no effort level.
- **Must NOT flag, arm 3:** a line naming a concrete thing to check or a condition (a specific
  instruction, not a booster); a scope statement such as asking for the fuller version of a
  feature; a general think-thoroughly line standing in for a hand-written plan, which I8's base row
  favors; a per-turn `ultrathink`; and, on an `opus-5-5` target, a think-carefully line I8-f
  already flags, which reports there so the line carries one finding.
- **High-consequence areas:** emphasis there is still flagged. A safety gate, a destructive or
  irreversible action, a security or permission boundary, or an external contract keeps its
  directive in plain words with its scope and reason; the marker is downgraded like any other. A
  rule there that must hold every time belongs in a hook, deny rule or CI check, not a louder line.
  Not flagged: a stated hard precondition. An ordering an API genuinely requires ("resolve
  the ID first; the call fails without it") is a fact and stays; emphasis set on it is still
  downgraded. Not flagged: a document *about* the pattern, on the same audience test I8-b
  applies. This row is the canonical instance.
- **Remediate:** for arm 1, normal conditional phrasing: "Use this tool when …". For arm 2, replace
  the blanket default with the condition it was standing in for: "Use [tool] when `<the condition
  the default stood in for>`." Verify per Deletion tiers (a consequential removal needs a
  closed watch, an editorial one does not); watch for overtriggering receding, not just continued
  triggering. For arm 3, recommend the effort level as the control (the session's, or the
  skill's or agent's `effort` field) and leave the line in place as a nudge; cutting it is I1's or
  I4's call once effort carries the intent, never this arm's.
- **Source:** prompting best practices, "Tool usage" (dialing back aggressive trigger language, with
  a worked example), "Overthinking and excessive thoroughness" (targeted instructions over blanket
  defaults), and "Migration considerations" (anti-laziness prompting). Claude Code best practices,
  "What you can stop doing" (its emphasis row for arm 1's framing and its thoroughness row for arm
  3) and "Write a specific prompt" (effort as the main control for arm 3). Pointer: [best
  practices, what you can stop
  doing](https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing) and [write a
  specific prompt](https://code.claude.com/docs/en/best-practices#write-a-specific-prompt);
  correlate with [the post,
  boosters](https://claude.dev/blog/unhobbling-agent-harnesses/#boosters), whose own
  framing this row does not adopt. Arm 3 recheck trigger: the table drops or reverses its
  thoroughness row, or a docs page ties thoroughness wording to the effort setting.
- **Recheck trigger:** the three prompting best-practices sections above changing, the Claude Code
  best-practices table dropping or reversing its emphasis row, or any model guide stating that a current
  model undertriggers and needs emphasis restored, which would re-open the scoping question.
- **That trigger fired on 2026-10-01, and the arms stand.** Two current guide sections on tool
  and search triggering (pointers below) were re-read that day; neither asks for emphasis or a
  blanket default back. So the row stays unscoped and keeps both arms, with one fence added:
  **Must NOT flag a search instruction scoped to a named class of facts**, even when it overrides
  the model's own judgment that no search is needed. That is a targeted condition, the arm-2
  remediation's own shape, not a blanket default; a line discouraging tool use is I36's.
  Pointer: [Sonnet 5.5 guide, tool use in
  chat and knowledge
  work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#tool-use-in-chat-and-knowledge-work)
  and [Fable 5.1 guide, search triggering at low
  effort](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#search-triggering-at-low-effort).
  **Recheck trigger, restated:** a model guide asking for forced-compliance
  emphasis or a blanket tool default to be restored on a current model, which re-opens the scoping
  question; a guide describing under-triggering and prescribing a targeted condition does not.
- **Re-read against the Haiku 5.5 guide on 2026-10-10; the arms stand.** On our reading the
  section below agrees with arm 2 and asks for nothing the restated trigger watches, so the row
  stays unscoped with no change.
  Pointer: [Haiku 5.5 guide, accurate search
  results](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#accurate-search-results).
  Recheck trigger: the restated trigger above.
- **Routes to the findings relay.** I28 and I29 (scanner-fed) and I30 to I33 (lane-fed, admitted
  through `--from-lane`) are the checks in this catalog whose findings reach `review:fanout`'s apply
  relay, behind `--persist-findings`. I28's two arms carry one
  crosswalk rule id each, `harness-config/audit-instructions/rule-coercive-emphasis` (arm 1) and
  `harness-config/audit-instructions/rule-blanket-tool-default` (arm 2), both `IMPORTANT`, argued in
  [the severity crosswalk](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/contracts/detector-findings/README.md).
  Arm 3 (`I28-c`) and every other check here stay report-only: no crosswalk row, no relay. I32 relays as `error`
  (`CRITICAL`) on the marketplace arm and `warning` (`IMPORTANT`) on the user and project arm. The persist mechanics,
  including the body-scope fence, are [context/persist-findings.md](../context/persist-findings.md).
- **Arm 1's remediation is a downgrade, never a deletion.** The directive survives verbatim and only
  its volume changes. A proposal that removes the instruction rather than its shouting has misread
  the check. The Source's own worked example drops a leading `CRITICAL: You MUST` and keeps the
  instruction, dropping only the shout.
  **One byte may legitimately differ: sentence-initial capitalization.** Where the emphasis is a
  *leading* wrapper, dropping it promotes the next word to sentence-initial position, so
  `…MUST resolve the item id` becomes `Resolve the item id`. That is forced by the edit, not a
  rewrite of the directive, and the Source's own example makes the same change (`use` → `Use`).
  Verbatim survival is therefore asserted **apart from that capitalization**; any other change to
  the directive's wording means the remediation overreached.
- **Body-scoped when it routes to the relay.** No emitted finding may carry a remediation that
  edits a `description`, a `when_to_use`, or a quoted `'trigger phrase'`:
  those fields are routing text, so such an edit is an auto-invocation regression rather than a
  debatable suggestion (the `skill-quality` plugin's `check-skill.sh` gate, where it runs, warns on
  a dropped trigger phrase against the base ref). A
  coercive phrase inside a description is still a real observation. It is reported to the human
  and never routed to the relay.
- **Scanner selection scope, deliberately narrower than the Detect prose.** Two forms the class
  covers are **not** mechanically selected, recorded here rather than left as a silent gap: a
  **whole bolded sentence** used as a shout, and a **general all-caps imperative run** beyond the
  fixed marker list. Both are too common in ordinary technical prose to select without a false-
  positive rate that would swamp the relay. A bold list-item label or a defined term at its first
  use is structure, not a shout, and a regex cannot tell it from a bolded rule;
  all-caps runs collide with acronyms, file names, and env vars. The model lane still judges them
  under this row; only the deterministic scanner withholds. Widening either is a calibration
  change that lands in the scanner with fixtures. The scanner selects nothing for arm 3: whether a
  thoroughness line stands in for an effort level is a judgment about the surface, not a phrase.

### I29: Body prose that restates the always-in-context description, or a sibling section

Tier `mechanical` · Authority `HOUSE` · Severity `warning` · Surfaces: skill bodies, agent
definitions, and any markdown file whose listing `description` is already in context. Unscoped.
The defect is session knowledge, not a model-era scar.

- **Detect:** two arms of one defect, body copy the model already has loaded:
  1. **Description-restatement**: an H2 section whose content is *wholly* recoverable from
     the file's own `description` (the capability sentence; the Use-when / Not-for tail is
     stripped before comparison so a trigger list cannot rescue or manufacture a finding).
  2. **Sibling-section-restatement**: an H2 section whose content is wholly recoverable from
     another H2 section of the same file.
- **Must NOT flag: partial overlap.** Most Purpose sections open with a sentence echoing the
  description and then add a failure mode, a path, or a threshold. Flagging the echo guts them.
  The finding keys on a section whose every content unit is recoverable; one unique content
  token is enough to stand the section down.
- **Must NOT flag: inline fencing.** A bolded `What tidy is NOT` sub-block inside `## Purpose`
  is the upstream inline pattern, not a standalone heading, and is not a section.
- **Must NOT flag: short orientation.** A section whose normalized text is under the scanner's
  length/token floor is a deliberate short restatement in a genuinely short skill, left to the
  model-graded lane. The mechanical scanner stays silent; the lane may still judge it.
- **Must NOT flag: footer / index headings as findings.** `## Cross-references`, `## Sources`,
  `## History`, `## External authority`, `## Recheck triggers` are sources for sibling
  comparison and are never themselves a restatement finding.
- **Remediate:** cut the body restatement. **Never** edit the `description`, `when_to_use`, or
  a quoted `'trigger phrase'`. The always-in-context field stays; only the body copy that
  restates it is removed. Verify by re-running `restatement-scan.py`. The heading should
  disappear from the candidate list.
- **Routes to the findings relay** behind `--persist-findings`, same producer contract as I28.
  The two arms carry one crosswalk rule id each,
  `harness-config/audit-instructions/rule-description-restatement` (arm 1) and
  `harness-config/audit-instructions/rule-sibling-restatement` (arm 2), both `IMPORTANT`.
- **Body-scoped when it routes to the relay.** The scanner never points at frontmatter. A
  description-level concern is reported to the human, never routed to the apply relay.

---

### I30: Dated verification stamp with no recheck trigger

Tier `mechanical` · Authority `HOUSE` · Severity `warning` · Surfaces: all. Unscoped. Generalizes
I19 from benchmark figures to every dated claim about a harness, a tool, an upstream page, or a
measurement.

- **Detect:** a claim carrying an as-of date ("verified 2026-07-13", "as of 2.1.240") but no
  observable event that would re-open it. A pointer record (the decision and a pointer to the
  exact source section) carries no stamp. A stored value, a recorded number or string copied or
  measured from upstream, carries an as-of date and a recheck trigger beside it; a dated stamp
  that lacks the trigger is the finding, whether or not its pointer is present.
- **Must NOT flag:** a dated stamp whose trigger lives in a named owner record the site points at
  ("recheck per `reference/parent-contract.md`"); a CHANGELOG entry, which is history by
  design; an ADR, since ADR changes go through `/architecture:adr` (if enabled); a date that is data (a release date in a table) rather than a verification stamp.
- **Must NOT flag: a moving ref or an undated version literal** (`main`, a branch name, "requires
  2.1.200"). With no as-of date there is no stamp for this row to judge. When the evidence in hand
  shows the literal is stale, report it under [Out-of-catalog defects](#out-of-catalog-defects).
- **Remediate:** add the trigger as an observable event (a release note naming the flag, the
  pointed-at section changing the value the decision rests on, a version floor moving), or point
  the site at the dated owner record.

---

### I31: Migration-relative phrasing in skill bodies and the files they load

Tier `behavioral` · Authority `HOUSE` · Severity `warning` · Surfaces: a skill's `SKILL.md` and
every file it loads on invocation or reads on demand, such as `reference/`, `context/`,
`references/`, and `actions/` files, root-level spokes (`formats.md`), and per-slice
`<slice>/README.md` spokes; and a file a memory surface points the model at to read (e.g.
`~/.claude/references/*.md`). Unscoped. Every one of these loads into the model's context, so the
phrasing costs the same wherever it sits.

- **Detect:** "now works differently", "no longer", "also counts", "instead of the old", "since
  the change", and the like, describing a diff against a prompt or harness version the reader
  never saw.
- **Must NOT flag:** a structural contrast between two current alternatives ("separate body Bash
  calls rather than pre-compute lines" names two present mechanisms); a CHANGELOG or ADR; a dated
  record (pointer, as-of date, recheck trigger) whose trigger legitimately names the prior state.
- **Remediate:** state the current rule and its reason in the present tense; move the history to
  the CHANGELOG or an ADR.

---

### I32: Routing text that names a skill that does not resolve

Tier `mechanical` · Authority `HOUSE` · Severity `error` (marketplace arm), `warning` (user and
project arm) · Surfaces: descriptions, `Not for` and `Skip when` clauses, Boundary and Sibling
sections, any spoke that says "use `/<plugin>:<skill>`", and routing text on a user or project
surface (CLAUDE.md, a natively read AGENTS.md, rules, a user or project skill or agent).

- **Detect:** two arms.
  1. **Marketplace arm, `error`:** a `/<plugin>:<skill>` or `<plugin>:<skill>` reference whose
     target has no `plugins/<plugin>/skills/<skill>/SKILL.md`, or a routing sentence naming a
     plugin where a skill is required.
  2. **User and project arm, `warning`:** on a user or project surface, a routed skill name that
     resolves to no plugin, user, project, or nested skill directory and appears in no skill
     listing the run can see.
- **Evidence basis for arm 2:** the session's skill listing plus the plugin, user
  (`~/.claude/skills/`), project (`.claude/skills/`), and nested skill directories the inventory
  reached. The finding cites which of those it checked. It is a `warning` rather than an `error`
  because one session's listing is not every session's: a skill can be missing here and present
  where the surface is actually read.
- **Must NOT flag:** references to bundled Claude Code skills marked as bundled; a name that could
  be bundled, claude.ai-synced (an `anthropic-skills:` name, or a directory under
  `~/.claude/skills/synced/`), or gated by settings, environment, plan, or host, since none of
  those rosters can be enumerated from files; a capability named by class ("a visualization
  capability") that deliberately avoids a binding; a reference inside a fenced example.
- **Stamp:** we treat `anthropic-skills` as the namespace reserved for skills synced from
  claude.ai, and `~/.claude/skills/synced/` as their download directory. Pointer:
  <https://code.claude.com/docs/en/skills#when-a-synced-skill-name-matches-another-command> and
  <https://code.claude.com/docs/en/skills#where-synced-skills-load>. **As of 2026-09-27.**
  **Recheck trigger:** that page stops reserving the namespace or naming the directory, or a
  release note moves synced skills to another namespace or directory.
- **Remediate:** name the skill that exists, or describe the capability by class per the
  seam-phrasing convention; never leave a route to nowhere.

---

### I33: Sibling-file meta-commentary

Tier `behavioral` · Authority `HOUSE` · Severity `info` · Surfaces: every file a skill loads on
invocation or reads on demand other than its `SKILL.md`, such as `reference/`, `context/`,
`references/`, and `actions/` files, root-level spokes (`formats.md`), and per-slice
`<slice>/README.md` spokes; and a file a memory surface points the model at to read (e.g.
`~/.claude/references/*.md`).

- **Detect:** a spoke that opens by describing its own role and loading ("this file is read by
  step 3", "loaded when the skill runs in mode X", "the hub links here") rather than stating its
  content; the model reads a description of the file instead of the file.
- **Must NOT flag:** a one-line scope note that bounds the file's subject ("Windows only"); the
  hub's own index table, which is where loading conditions belong; frontmatter.
- **Remediate:** delete the self-description; keep the loading condition in the hub's index row.
- **Reporting:** one finding per spoke, anchored by an excerpt (`e:`) over the opener sentence, with
  its heading path as the duplicate discriminator. A whole-surface (`s:`) anchor survives this row's
  own remediation, so it never keys an I33 finding. I33 is lane-only (no pre-scan seed), and each
  lane brief restates the Must NOT flag fences above.

---

### I34: Maintainer rationale inside model-facing YAML comments

Tier `behavioral` · Authority `HOUSE` · Severity `warning` · Surfaces: `SKILL.md` and
agent frontmatter, and any YAML block the model receives. A `#` comment in those surfaces is
loaded with the rest of the file, so a history narrative there is the same defect as one in a
skill body.

- **Detect:** a `#` comment in frontmatter or a model-loaded YAML block that justifies a value to
  maintainers ("kept at 5 because the old model rambled", "see PR 1234").
- **Must NOT flag:** a comment that states the current rule the value encodes ("cap is the
  working-memory budget"); comments in files the model never loads.
- **Remediate:** move the rationale to the CHANGELOG, an ADR, or a maintainer-facing `AGENTS.md`;
  leave the value and, at most, a present-tense reason.

---

### I35: Settled-answers instruction where later steps revise earlier ones

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all · Model scope:
`opus-5-5`, `fable-5-2` (two guides state the cost but disagree on where the line belongs, so they
do not converge; promotion gate unmet, see the `fable-5-2` widening below).

- **Detect:** an instruction telling the model to treat earlier answers as settled and not go back
  over them ("treat that answer as done", "don't revisit earlier answers"), on a surface that
  governs long analysis, investigation, review, or an agentic task where a later step can show an
  earlier one wrong.
- **Remediate:** remove it from that surface. Where a long-chat surface also carries it, keep it
  there only if the surface's work tolerates the model being less likely to point out its own
  earlier mistake.
- **Must NOT flag:** on an `opus-5-5` target, the instruction on a long-chat or project surface for
  short back-and-forth follow-ups, which is the shape the Opus 5.5 guide recommends (for
  `fable-5-2`, see the widening below); a document *about* the pattern, on the audience test I8-b
  applies.
- **Source:** Opus 5.5 guide, "Thinking instructions in chat system prompts" (where to leave the
  instruction out, and its cost to self-correction).
  **As of 2026-09-23** (our probe: the guide's raw `.md`, hash as in I8-c). **Recheck trigger:**
  that section dropping the carve-out, or a second model guide stating it.
- **Widened to `fable-5-2` on 2026-11-09**, when the trigger above fired: the Fable 5.2 guide
  reports that these lines cut the model's thinking on follow-ups and also made it much worse at
  catching errors in answers it had already given, and asks for them to be left out where
  re-examination matters. **The long-chat exemption narrows on this target:** that guide
  recommends the line on no surface and, before anyone adopts it, asks for a test showing the
  model still flags errors of its own, so on a `fable-5-2` target a long-chat surface carrying it with no such test recorded
  is a finding whose remediation is that test, not removal. **Unscoping considered and declined:**
  the two guides diverge rather than converge, so the promotion gate's convergence arm is unmet:
  the Opus 5.5 guide recommends the line on long-chat surfaces, while the Fable 5.2 guide
  recommends it on none. The Sonnet 5.5 and Haiku 5.5 guides state nothing on it, and a claim
  qualified to two models licenses nothing about the rest, the reading I8-c applies. Pointer: [Fable 5.2 guide, review instructions written for earlier
  models](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#review-instructions-written-for-earlier-models)
  and [Opus 5.5 guide, thinking instructions in chat system
  prompts](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5#thinking-instructions-in-chat-system-prompts).
  Recheck trigger: either section drops the cost, the Fable 5.2 section starts
  recommending the line on a surface, or a third model guide states the cost.
- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide states a settled-answers section or new self-correction cost, so the row stays scoped to
  `opus-5-5` (fallback-retained) and `fable-5-2`. Pointer: [Opus 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#where-to-start)
  and [Sonnet 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide adds settled-answers guidance.

### I36: Tool-discouraging language

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all · Model scope:
`sonnet-5-5` (a single guide states the claim; promotion gate unmet).

- **Detect:** a line that restricts tool or search use as a standing policy, naming no particular
  tool and giving no reason tied to one, or that ranks the model's recall above checking a source.
  The line must sit on a component that has, or hands work to an agent that has, a search or
  retrieval tool.
- **Remediate:** where the component's work depends on facts that change, propose replacing the
  line with the guide's form at the pointer; otherwise propose deleting it. That form is targeted,
  not a blanket default, so the replacement does not reach I28.
- **Must NOT flag:** a limit on one named tool that carries its own reason (side effects, cost, a
  rate limit, a slow or destructive tool), which is the surface's to set. I11's steering from an MCP
  tool to an equivalent CLI, which redirects tool use rather than discouraging it. A surface with
  no tool that could check a fact. A document *about* the pattern, on the audience test I8-b
  applies.
- **Adjacent rows:** I28 flags the opposite calibration, emphasis written to force a trigger; one
  line is never both. I17-d covers reduced tool reach with thinking off, on `sonnet-5`.
- **Source:** Sonnet 5.5 guide, "Tool use in chat and knowledge work". Pointer: [Sonnet 5.5 guide,
  tool use in chat and knowledge
  work](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#tool-use-in-chat-and-knowledge-work).
  Recheck trigger: a second model guide stating the claim, which meets the
  promotion gate and unscopes the row, or the section dropping it.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** On our reading the section below
  does not state this row's claim, so it neither widens nor unscopes the row. Pointer: [Haiku 5.5
  guide, accurate search
  results](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#accurate-search-results).
  Recheck trigger: that section asks for tool-discouraging language to be
  removed.
- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide states I36's tool-discouraging-language claim (their search sections instead address
  over-reading and runaway web searches in specific research tasks), so `sonnet-5-5` stays as a
  fallback-retained scope and the row does not widen. Pointer: [Opus 5.6 guide, keep research
  focused](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#keep-research-focused)
  and [Sonnet 5.6 guide, limit long web
  research](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#long-web-research).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide asks for tool-discouraging language to be
  removed.

### I37: Harness text after every tool result

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all, chiefly hook
instruction text and text that configures a harness · Model scope: `sonnet-5-5` (a single guide
states the claim; promotion gate unmet).

- **Detect:** in an interactive session (one where the user can type while a turn runs), any
  configuration or instruction that adds model-visible text of any kind after every tool result
  without a condition. In Claude Code the
  mechanical form is a `PostToolUse` hook whose matcher covers every tool and which returns
  `additionalContext` on every call; elsewhere it is an instruction to a harness to append text on
  every step. For why the frequency matters, follow the pointer.
- **Remediate:** gate the text on the condition that needs the model's attention (a narrower
  matcher, a failure, a threshold) and delete any figure nothing acts on. For a harness built on
  the API, place the text as the pointer's section directs rather than as this row restates it.
- **Must NOT flag:** the API's own task-budget feature, which this row does not cover. A hook that
  fires on a narrow condition or only occasionally. A run where nobody can type mid-turn, such as a
  non-interactive `-p` run or an unattended lane. Hook output that reaches only the user, such as a
  status line or a transcript notice. A document *about* the pattern, on the audience test I8-b
  applies.
- **Adjacent rows:** I23 covers a model directed to stop or hand off on a budget, on any target,
  and a surfaced count only on a Fable target; this row covers where and how often harness text
  lands. A bare countdown draws I23 only on Fable and this row only on Sonnet 5.5, so it never draws
  both; a countdown paired with a stop directive can draw both on Sonnet 5.5, I23 for the directive
  and this row for the cadence.
- **Source:** Sonnet 5.5 guide, "Mid-turn user messages". Which hook output reaches the model is
  read from hooks, "PostToolUse decision control". Pointer: [Sonnet 5.5 guide, mid-turn user
  messages](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#mid-turn-user-messages-and-task-budgets)
  and [hooks: PostToolUse decision
  control](https://code.claude.com/docs/en/hooks#posttooluse-decision-control).
  Recheck trigger: a second model guide covering the same topic, which meets
  the promotion gate and unscopes the row, or that section changing which kinds of per-step text
  it covers.
- **Considered for `haiku-5-5` on 2026-10-10 and declined.** The trigger above fired on the
  same-titled section below; on re-read it does not cover this row's topic, text added after every
  tool result, so the gate stays unmet and the row neither widens nor unscopes. Pointer: [Haiku 5.5 guide, mid-turn user
  messages](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5#mid-turn-user-messages).
  Recheck trigger: that section covers per-step text added after tool results.
- **Considered for `fable-5-2` on 2026-11-09 and declined.** The Fable 5.2 guide asks a harness to
  append a reminder only after several tool-calling steps in a row gave the user nothing to read.
  That is text gated on a condition, which this row's Must NOT flag already admits, and the guide
  says nothing against text added after every tool result, so the gate stays unmet and the row
  neither widens nor unscopes. Pointer: [Fable 5.2 guide, keep users informed during long
  turns](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#keep-users-informed-during-long-turns).
  Recheck trigger: that section covers text added after every tool result.
- **Considered for `opus-5-6` and `sonnet-5-6` on 2026-12-21 and declined.** Neither 5.6 prompting
  guide warns against unconditional text after every tool result: the Opus 5.6 slow-command
  reminder is conditional on a slow command (which this row's Must NOT flag already admits), and
  the Sonnet 5.6 guide is silent on per-step tool-result text, so `sonnet-5-5` stays as a
  fallback-retained scope. Pointer: [Opus 5.6 guide, speed up slow
  commands](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-6#slow-commands)
  and [Sonnet 5.6 guide, where to
  start](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-6#where-to-start).
  As of: 2026-12-21. Recheck trigger: either 5.6 guide covers unconditional text added after every
  tool result.

### I38: Progress-update suppressor

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped.
Promotion gate MET: two model guides state the claim (see Source).

- **Detect:** an instruction that keeps the model from writing user-facing updates while it works,
  such as "hold all findings for the final response", "don't narrate", or "no interim updates". We
  treat such a line as written for models that over-narrated: on current models it leaves long
  runs silent.
- **Remediate:** remove the line first, then re-test. Where more updates are still wanted, say when
  user-facing text is wanted and what each update holds (a line before the first tool call, a
  short recap at the end), rather than restoring a blanket rule. Verify per Deletion tiers (a
  consequential removal needs a closed watch, an editorial one does not).
- **Must NOT flag:** a contract for the shape of the final message, such as a return block with
  no preamble or a report that leads with what the human owes; it says nothing about text between
  tool calls, and the posture catalog's P11 covers the end-of-run report. A component whose
  interim text no person reads, such as a dispatched worker whose parent reads only its final
  message. "Narrate" used to mean "describe as", such as "do not narrate the diagram as complete".
  A document *about* the pattern, on the audience test I8-b applies.
- **Adjacent rows:** I8-e flags the opposite calibration, a forced status rhythm; one line is
  never both. I8-b flags severity gates that drop findings from the output; a line that defers
  findings to the final response drops none, so it is this row's, not I8-b's, even though the
  canonical phrase names findings.
- **Source:** Sonnet 5.5 guide, "User-facing progress updates", and Fable 5.1 guide, "Ask for
  user-facing progress updates": each prescribes removing such lines, which meets the promotion
  gate. The Opus 5.5 guide's "User-facing progress updates" states the mechanism (between-tool
  notes return as thinking blocks) but not the removal. Correlate: the vendor `prompt-audit`
  procedure's update-suppressor row, read at the commit
  [bundled-claude-api.md](bundled-claude-api.md) pins. Pointer: [Sonnet 5.5 guide, user-facing
  progress
  updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-sonnet-5-5#user-facing-progress-updates)
  and [Fable 5.1 guide, ask for user-facing progress
  updates](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1#ask-for-user-facing-progress-updates).
  As of: 2026-10-04 (our probe: the Sonnet 5.5 guide's raw `.md`, 27,655 bytes, MD5
  `8882d6ac74e44290ce4b4475ee1ce1c8`; the Fable 5.1 guide's raw `.md`, 55,050 bytes, MD5
  `201e051e3710e130ca3505b647da53a3`). Recheck trigger: either section stops prescribing the
  removal, which re-opens the scoping question, since the gate then rests on one guide.

### I39: Contradiction inside one file

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: all. Unscoped.

- **Detect:** two directives in one instruction surface that constrain the same act and prescribe
  incompatible actions for at least one input that triggers both, with nothing in the surface
  arbitrating between them. A file and the files it pulls in by `@path` import count as one
  surface here, the same resolution I15 applies before pairing, so a contradiction between a
  `CLAUDE.md` and its import is reported once, under this row.
- **Why it is not I15:** I15's unit is a pair of surfaces, and its pre-scan drops two directives in
  the same file by construction (its must-not-flag case 1). That case stands; this row covers what
  it leaves out.
- **Must NOT flag:** the lane cases I15 applies to a pair, read inside one surface: a deference
  clause, a general rule with a narrower exception, different scopes of one topic, a scope
  declaration, disjoint conditions, and the same word with two referents. Each is listed with its
  gate in the must-not-flag set of [conflict-gates-and-pass.md](conflict-gates-and-pass.md). Also a document
  *about* the pattern, on the audience test I8-b applies.
- **Remediate:** quote both lines. Propose keeping one and removing or rewording the other where the
  surface's own text shows which is current; otherwise report the pair as `unresolved` and say what
  the operator has to decide.
- **Reporting:** one finding per pair, with both lines as its two sites, the pairwise row I15 uses.
  I39 is lane-only (no pre-scan seed); each lane brief restates the Must NOT flag fences above.
- **Source:** memory, "Write effective instructions", its consistency guidance (contradicting
  instructions and an arbitrary pick), which names no same-file limit. Pointer: [memory: write
  effective
  instructions](https://code.claude.com/docs/en/memory#write-effective-instructions).

### I40: Own-repository history reference in an agent definition

Tier `mechanical` · Authority `HOUSE` · Severity `warning` · Surfaces: agent definitions
(`agents/*.md`, plugin or project). Unscoped. A dispatched agent cannot open the pull request or
issue it is pointed at, so the reference costs context and carries no rule. The skill-side check
is `/skill-quality:check`'s; this row covers the agents it does not read.

- **Detect:** a reference into the audited repository's own history: a bare `#1234`, `PR #1234`,
  "added in #N", "fixed by PR 1234", or an incident narrative ("after the lane stalled in
  September") that explains why a line exists instead of stating the rule.
- **Must NOT flag:** a code span; a cross-repository `owner/repo#N`, which names an upstream
  record; a `TODO(#N)` marker; fenced or indented code; a bare `#N` whose paragraph or bullet run
  also cites N upstream, as `owner/repo#N` or an `/issues/N` or `/pull/N` URL (a pointer record
  naming its upstream bug); any line inside a stored-value record block, meaning a paragraph or
  bullet run that carries an as-of date and a recheck trigger anywhere in it. These are the
  exemptions `/skill-quality:check` applies to skills, so one line gets one verdict on either
  surface.
- **Pre-scan:** `instruction-scan.sh` seeds the number forms as `I40` rows on `agents/*.md` paths
  only, with the exemptions above; incident narratives are lane-only.
- **Remediate:** state the rule in the present tense and move the history to the CHANGELOG, an ADR,
  or the commit message. An upstream bug the line works around becomes a pointer record.
- **Source:** `/playbooks:skill-authoring` `## Agents`, which applies its history rule to agent
  definitions; skill authoring best practices, "Avoid time-sensitive information". Pointer:
  [avoid time-sensitive
  information](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#avoid-time-sensitive-information).
  Recheck trigger: `/playbooks:skill-authoring` `## Agents` changes its history rule or its
  exemptions, which re-derives this row's Must NOT flag set and the scanner's.

### I41: Unneeded text in an agent definition

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: agent definitions.
Unscoped.

- **Detect:** a passage that fails the deletion test "could the model already know this?": a role
  preamble ("You are an expert reviewer"), a restatement of the tools the frontmatter already
  grants, the dispatching skill's own workflow the agent never acts on, or general engineering
  advice the model follows unprompted. An agent definition loads in full on every dispatch, so
  each such line is paid for on every call.
- **Must NOT flag:** the agent's return contract, scope fence, or stop rules, which the parent
  depends on; a repo-specific fact the model cannot derive (a path, a command, a convention that
  differs from the default); a protected class in the instruction exception register, on I4's
  terms.
- **Adjacent rows:** on an agent definition, a line I1 or I4 would flag is reported once, under
  this row. I29 covers body text that restates the description.
- **Remediate:** cut it. The cut is editorial (Deletion tiers) unless the line governs a situation,
  in which case it is enforced when a located check already enforces it (I5), else consequential
  and needs a closed watch.
- **Source:** `/playbooks:skill-authoring` `## Agents`; skill authoring best practices, "Concise is
  key". Correlate: the vendor `prompt-audit` procedure's Step 3 deletion rule, read at the commit
  [bundled-claude-api.md](bundled-claude-api.md) pins. Pointer: [concise is
  key](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#concise-is-key).

### I42: Rigid step script for judgment work in an agent definition

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: agent definitions.
Unscoped.

- **Detect:** a numbered or ordered procedure that fixes each move of a task where several
  approaches are valid and the right one depends on what the agent finds (review, diagnosis,
  research, design), so the script pins an approach the agent should choose.
- **Must NOT flag:** a sequence for a fragile or order-dependent operation (a migration, a git
  history rewrite, a script the agent must run exactly), a step another step consumes the output
  of, or a fixed output shape the parent parses. Low freedom is right there.
- **Adjacent rows:** I8's base row covers enumerated behaviors the model performs from a brief
  instruction on any surface; on an agent definition a line both rows fit is reported once, under
  this row.
- **Remediate:** replace the script with the goal, the constraints, and what done looks like; keep
  exact steps only for the fragile parts. Verify per Deletion tiers.
- **Source:** `/playbooks:skill-authoring` `## Agents`; skill authoring best practices, "Set
  appropriate degrees of freedom". Pointer: [set appropriate degrees of
  freedom](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#set-appropriate-degrees-of-freedom).

### I43: Code-ownership grant with no diff-and-summary review

Tier `behavioral` · Authority `ANTHROPIC-DOCS` · Severity `warning` · Surfaces: CLAUDE.md, AGENTS.md, rules, appended system prompts · Model scope: `fable-5-2`.

- **Detect:** a surface that loads for an agent grants it ownership of the code base (the guide's sentence "You are the owner and long-term maintainer of this codebase, and its design is up to you" or a paraphrase that hands the agent the design), while the review that gates that repository's agent-authored changes does not compare the closing summary with the diff: no review criterion lists the diff's changed files and checks that the summary states each one.
- **Must NOT flag:** a grant in a repository whose review criteria, its own or the org criteria its `standards_repository` names, already check every changed file against the summary for a grant on that surface; a grant scoped to a directory whose changes another reviewed surface covers; the guide's sentence quoted as an example inside a reference or eval fixture that no session loads as instructions.
- **Adjacent rows:** a grant and a scope-limiting rule ("no drive-by refactors") loaded together is I15's conflict; report it there, since the guide says the scope rule does not cancel the grant.
- **Remediate:** add a review criterion where the repository's review lane reads it: list the diff's changed files, and flag each one the closing summary or PR body does not state, small edits included. Or remove the grant from that surface.
- **Source:** Prompting Claude Fable 5.2, "Say who owns the code": the closing summary often left out small changes, so review the reported diff and the summary. Eval L-A9 (`plugins/evals/long-tasks/`, arms `fable-5-2-medium` and `fable-5-2-medium-ownership`) measured the grant's effect here. Pointer: [say who owns the code](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#say-who-owns-the-code).

---

## Stopping condition

Authority `OPINION` · applies to I6 and I8 · **enabled by default**, opt out with
`--no-stopping-condition`.

Neither I6 nor I8 carries an a-priori bound: I6's only escape is a rewrite concession and I8's
remediation is unconditional, so both trim without a floor. This rule **withholds** findings rather
than emitting them, which is why it inverts the `OPINION` default above. Disabling it does not make
the audit more conservative, it removes the only bound on two trimming checks and makes both strictly
more aggressive.

- **Withhold** an I6 or I8 proposal where the instruction guards a high-consequence area: a safety
  gate, an irreversible or destructive action, a security or permission boundary, an external
  contract, or genuine ordering another step depends on. De-prescription is the default posture; it
  is not the posture in the places where being wrong is expensive. A step a located check already
  enforces is not withheld on these grounds: the check guards it, so it goes per I5's enforced
  route, and a protected class in the instruction exception register still holds there.
- **Report every withholding** in the run's own section, naming the check it moderated and the
  ground. A silently suppressed finding reads as coverage.
- **Source:** none. A high-consequence carve-out appears on no official page, and it is the
  calibration knob the de-prescription guidance (I8's Fable 5 source) leaves unset.

---

## Out-of-catalog defects

No check id. This section admits a real factual defect a lane observed **incidentally**, with the
evidence already in hand, that no row's Detect and Surfaces fit: a stale version literal with no
as-of date, a wrong statement about what an operator's config file contains, a path that no longer
exists. It is not a search mandate. Lanes never hunt for general factual errors, and they never file
such a defect under the nearest row, since a row stretched to fit carries that row's severity and
remediation into a case its Detect never described.

- **Report** it in the skill body's Out-of-catalog subsection with Check `out-of-catalog`, the
  evidence that shows it false, and a proposed correction.
- **Verify** it in Phase C like any proposal, with its own refutation: reproduce the cited evidence,
  then ask whether the claim is false today. A defect whose evidence does not reproduce is dropped.
- **Route** it by class when an owner is enabled: doc or config drift to a doc/config drift
  auditor, copied or stale upstream content to a provenance auditor, each named by class or with
  "when enabled". With no such owner enabled, the report here is the whole disposition.
- **Never relayed.** These rows are never written by `--persist-findings` and never reach
  `emit-findings.sh`.

---

## AGENTS.md content-home advisory

No check id, no severity, no Finding ID, no diff. Where the memory layer's content lives is not a
model-era question, so this is a routing note in the report's Routing subsection, never a row in the
findings table, and never relayed by `--persist-findings`.

- **Fires** under scope `all` or `claude-md`, once per tracked project file named `CLAUDE.md`,
  root or nested, outside any `.claude/`, `node_modules/`, `vendor/` or `.git/` tree, whose content
  is anything other than the single line `@AGENTS.md`. Those are the files migrate's plan covers.
  Phase A's records already hold the file. `.claude/CLAUDE.md` never fires: migrate does not plan
  it, and a shim there would import `../AGENTS.md`, not `@AGENTS.md`. `CLAUDE.local.md` and the
  user-scope `CLAUDE.md` never fire either: neither is a shared project file with an `AGENTS.md`
  counterpart. An upstream-owned or synced file routes to its owner per the Scope boundary instead.
  **Claim:** migrate's plan skips every path under those four trees. **Basis:**
  `instruction_dirs()` in `skills/migrate/scripts/plan-migration.sh` and `IP_EXCLUDED_TREES` in
  `scripts/lib/discover.sh`, both in the `instruction-placement` plugin. **As of:** 2026-10-01,
  instruction-placement 0.17.0. **Recheck:** when that plugin's CHANGELOG says migrate plans a new
  location.
- **Says**, per file:

  > `<path>` holds project instructions that could live in `AGENTS.md`, where other coding agents
  > read them too. Plan the move with `/instruction-placement:migrate plan`. Keep the `CLAUDE.md`
  > as the one-line `@AGENTS.md` shim: it is what loads `AGENTS.md` wherever a `CLAUDE.md` is read
  > instead, and in sessions that read no `AGENTS.md` at all. Migrate's `cutover-check` decides when
  > shims can come out; this audit never does. Claude-specific text goes to
  > `.claude/rules/<topic>.md` with a `paths:` glob, per migrate's routing.

- **Presence gate.** Name `/instruction-placement:migrate plan` when the `instruction-placement`
  plugin is enabled. When it is not, the line names the same move (content to `AGENTS.md`, the
  `CLAUDE.md` kept as the `@AGENTS.md` shim) as a repository-wide change left to the operator.
- **Never** propose deleting a `CLAUDE.md`, emptying it, or removing its shim. When and whether a
  session reads `AGENTS.md` at all is recorded in
  [agents-md-liveness.md](../../../reference/agents-md-liveness.md); that record is why the shim
  stays.
- **Progressive disclosure is out of scope.** Whether the file should be split across load tiers is
  `/docs-hygiene:audit-progressive-disclosure` when the `docs-hygiene` plugin is enabled; when it
  is not, the advisory notes the question as unjudged.

---

## Output format

Findings are presented using the Phase D report table defined in the skill body
([SKILL.md](../SKILL.md)), one proposed diff per finding. The column set lives there and is not
restated here.

A clean audit ("No instructions flagged.") is a valid outcome. Behavioral-tier proposals are
always presented as proposals verified per Deletion tiers, never as confident removals.
