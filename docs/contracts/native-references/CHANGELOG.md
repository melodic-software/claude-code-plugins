# Changelog for the native-references convention

Notable changes to the native-references contract. Per the README's Versioning section, changing a
required part of the description phrase, the canonical gate token, or an enforceability verdict is a
major change; additive guidance is minor; clarification is a patch. The doc shipped README-only and
unnumbered, which this file reads as **1.0**; the entry below is the first recorded change and lands
the changelog the README said would arrive with it.

## [4.1.1] - 2026-12-23

Clarification: the README states the default `off` that 4.1.0 allowed, with the two plugins that
ship another one. `review` now defaults to `off` as well.

## [4.1.0] - 2026-12-22

Additive. A plugin may ship its `native_suggestions` option with the default `off`, and most now do:
the owner approved ending the suggestions by default on 2026-12-22. A plugin may also default its
option to `auto` and let each skill pick: in `planning`, `auto` is `off` in `/planning:plan` and `on`
in `/planning:draft-goal-condition`, whose condition is for `/goal`. `context-budget` keeps `on`,
because its suggested commands are the answer the person asked for (`/skill-doctor`, `/context`), and
`review` keeps `on` for now. Where the README says "`on` (the default)", read the default the
plugin's `plugin.json` declares. The dropped-layer fallback, `on`, is unchanged.

## [4.0.2] - 2026-12-08

Clarification: the `/code-tidying:tidy` and `/code-tidying:batch-simplify` adopter row records the
description phrase each carries and `batch-simplify`'s `## Native step` (integration `wrap`).

## [4.0.1] - 2026-12-02

Clarification: `off` shows nothing, not even a note that a suggestion was skipped or why. A
post-merge eval of writing:be-concise found runs that withheld the offer but said so.

## [4.0.0] - 2026-12-02

Major: an enforceability verdict changes. Every plugin carrying a suggest sentence now declares
`native_suggestions`, so the self-check fails, instead of advising on, a suggesting skill without
`${user_config.native_suggestions}` or a suggesting plugin without the option. The resolution
names the convention home `<home>` rather than a fixed `docs/conventions`, follows the plugin's
config doc for its file layers, and states ADR 0064 Decision 7's fallback for an invalid value.

## [3.7.0] - 2026-12-01

Additive. A plugin carrying a suggest sentence declares a `native_suggestions` setting (`on` or
`off`, resolved through the config cascade); the sentence gains `and native suggestions are on
(<config pointer>)`; an unattended run writes `Withheld suggestion (unattended): /<name>` instead of
dropping the sentence silently. The self-check reports a plugin that has not declared the setting,
as an advisory until every adopter has.

## [3.6.2] - 2026-11-11

Clarification. The gating-axis and listing-limit pointers no longer carry an as-of date or recheck
trigger, and the absence note on deferral conventions drops its date: none records an upstream
number or string.

## [3.6.1] - 2026-11-11

Clarification. The Boundary reference-file example of a stored value names a measured figure
instead of a probed behavior, per upstream-drift 6.0.0.

## [3.6.0] - 2026-11-11

Minor: guidance change. No required part of the description phrase, no canonical gate token and no
enforceability verdict changes.

- **Boundary reference records follow upstream-drift 5.0.0.** A record in a skill's Boundary
  reference file, a suggest sentence's basis record, and the Boundary section's sixth property now
  carry our decision and a section-anchored pointer; an as-of date and recheck trigger only where a
  row keeps a stored value. The table form for a pointer row is `| Decision | Pointer |`. Overlap
  store rows keep their recheck triggers: they are structured stored values.

## [3.5.0] - 2026-11-11

Minor: guidance change. No required part of the description phrase, no canonical gate token and no
enforceability verdict changes.

- **An unattended run drops the suggest sentence.** It neither suggests nor attempts a surface
  reserved for the person, where it used to record the sentence in its output (owner decision).

## [3.4.3] - 2026-10-31

Patch: clarification. No required part of the description phrase, no canonical gate token and no
enforceability verdict changes.

- **The Native step's item 7 names the `--unattended` flag.** It said "the bare `unattended`
  argument", which contradicted the skill-argument-shape contract's rule that an orthogonal
  modifier is a `--flag` accepted anywhere in the arguments
  ([#11572](https://github.com/melodic-software/claude-code-plugins/issues/11572)).

## [3.4.2] - 2026-10-31

Patch: clarification.

- **The Adopters table records `/discovery:read-docs`'s description phrase and `## Boundary`
  section** for the bundled `claude-code-docs` skill (integration `route`)
  ([#9105](https://github.com/melodic-software/claude-code-plugins/issues/9105)).

## [3.4.1] - 2026-10-27

Patch: clarification. The enforceability verdict stays reasoning-only.

- **The enforceability table says who writes a verdict.** A person or a session acting on the
  owner's recorded direction writes each verdict, never an unattended run
  ([#9105](https://github.com/melodic-software/claude-code-plugins/issues/9105)).

## [3.4.0] - 2026-10-01

Minor: additive guidance. No required part of the description phrase, no canonical gate token and
no enforceability verdict changes.

- **A Boundary reference file holds links-only records.** The reference file inside a skill that
  backs a `## Boundary` section now holds our decision in our words, a pointer to the exact
  upstream section, the as-of date and the recheck trigger, and no upstream text; a table form uses
  the header `| Decision | Pointer | As of | Recheck when |`. Existing `native-*` and `bundled-*`
  reference files keep the older four-part shape until
  [#5684](https://github.com/melodic-software/claude-code-plugins/issues/5684) converts them.
- **The convention's own upstream specifics are restated as records.** The gating-axes table, the
  description budget caveat and the suggest sentence's `<basis>` now point at the docs sections
  with an as-of date and a recheck trigger in place of restated page text.
- **The cloud-sessions link follows the docs site's new heading id.**

## [3.3.6] - 2026-09-30

Patch: clarification.

- **The Adopters table records `/prototype:explore-directions`'s and `/visualization:visualize`'s
  `## Boundary` sections and description phrases for the built-in `ClaudeDesign` tool**
  (integration `route`).

## [3.3.5] - 2026-09-30

Patch: clarification.

- **The Adopters table records the description phrases baked in `/context-budget:audit`,
  `/evals:methodology` and `/playbooks:fable-5`** for the bundled `explain-usage` skill, the bundled
  `claude-api` skill's `hillclimb` subcommand, and the bundled `claude-api` skill.
- **The Adopters table records `/prototype:explore-directions`'s and `/visualization:visualize`'s
  switch from a description phrase to a suggest sentence** for the bundled `design` skill, which a
  2.1.285 extraction reads as model-invocation-disabled.
- **The Adopters table records `/context-budget:audit`'s `## Boundary` section for `/context`**
  (integration `suggest`), beside its `explain-usage` section.

## [3.3.4] - 2026-09-29

Patch: clarification.

- **The Adopters table records the description phrase baked in `/claude-ops:observability`** for
  the bundled `explain-usage` skill.

## [3.3.3] - 2026-09-29

Patch: clarification.

- **The Adopters table records the description phrases baked in `/claude-config:audit-instructions`,
  `/claude-config:audit-permission-state` and `/claude-config:audit`** for the bundled `claude-api`,
  `fewer-permission-prompts` and `update-config` skills.

## [3.3.2] - 2026-09-29

Patch: clarification.

- **The Adopters table lists the first `builtin-agent` and `builtin-tool` Boundary sections**, from
  the 2026-09-29 triage of those lanes: the `Explore` agent in `discovery:explore`, the `Plan`
  agent in `planning:plan`, and `WebFetch` and `WebSearch` in `firecrawl:firecrawl`.

## [3.3.1] - 2026-09-29

Patch: clarification.

- **The Adopters table records the description phrases baked in `/source-control:commit` and
  `/source-control:pull-request`** for the bundled `commit` and `pr` skills and `/commit-push-pr`.

## [3.3.0] - 2026-09-29

Minor: additive guidance.

- **`builtin-agent` and `builtin-tool` are provenance classes.** The inventory now extracts
  Claude Code's built-in subagent types and built-in tools, and the overlap store can record a row
  against either. Their runtime relationship is `route` only: the model reaches them through the
  Agent tool or by tool name, never the Skill tool, and no person types them as a command.

## [3.2.2] - 2026-09-29

Patch: clarification.

- **The Adopters table lists the Boundary sections from the 2026-09-29 triage of every remaining
  discovered candidate**: `/autofix-pr` in `babysit-prs`, `/commit-push-pr` in `commit`,
  `/permissions` in `audit-permission-grants`, and new rows for `/bug` in `bugs:write`,
  `/install-github-app` in `github:advise`, and `/memory` in `claude-memory:stateless`.

## [3.2.1] - 2026-09-29

Patch: clarification.

- **The Adopters table lists the Boundary sections recorded against Claude Code 2.1.284**, across
  source-control, claude-config, verification, implementation, debugging, discovery, claude-ops,
  context-budget, session-flow, planning, and prototype. A stray blank line that split the table in
  two is removed.

## [3.2.0] - 2026-09-29

Minor: additive guidance.

- **`bundled-workflow` is a provenance class.** Claude Code bundles workflows (`deep-research`)
  beside its skills, and the overlap store can now record a row against one. Its runtime
  relationship is `route` or `suggest`, never `wrap`, because the Native step invokes through the
  Skill tool and a workflow is not a skill.

## [3.1.0] - 2026-09-29

Minor: additive guidance in the Runtime relationship section.

- **A model-disabled `suggest` row carries no description phrase.** The model never lists a
  `bundled-skill` carrying `model-invocation-disabled`, so a phrase in the component's description
  is dead text; the body's suggest sentence is the only baked line. The overlap self-check fails a
  row that sets `baked.description_phrase` on that combination
  ([#5303](https://github.com/melodic-software/claude-code-plugins/issues/5303)).

## [3.0.0] - 2026-09-28

Major: the canonical route-gate token changes, which the Versioning section names as a major change.
The suggest token from 2.0.0 is unchanged.

- **The route gate token is `resolves in this session`.** It was `resolves in your session`, which
  addressed the reader in a description that is injected into the system prompt. Anthropic's
  [skill-authoring best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#writing-effective-descriptions)
  say to always write a description in the third person (verified 2026-09-28). The old spelling is
  no longer an accepted variant; `claude-ops:audit-native-overlap` keys its parity checks on the new
  one ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The suggest
  sentence keeps `is available in your session (`, the person-facing token 2.0.0 added.

## [2.0.0] - 2026-09-28

Major. Two triggers from this convention's Versioning section fire together: an enforceability
verdict changes, and the canonical-token clause gains a second token. The one-owner amendment in
the Boundary section contributes. The 1.1.0 Boundary rule is unchanged.

- **The gate-token check is built.** The enforceability row that said "candidate check named, not
  built" now records the overlap self-check's presence-condition advisory as built. That verdict
  change is a major bump on its own.
- **A second token, `is available in your session (`.** `route` keeps `resolves in your session`,
  which the model observes in its listing. `suggest` uses the new token, which the person checks.
  Parity keys on the sentence shape `If /<name> is available in your session (`, never the bare
  phrase.
- **`wrap` is a body section, `## Native step: <name> (<class>)`.** It carries the gate token, the
  identity check, the mutation clause, the skip-and-report states including "mutation detected
  after a scoped invocation" and "resolved but degraded", and the caller's `unattended` argument.
- **Class table.** `builtin-command` takes `route` or `suggest`. `bundled-skill`,
  `plugin-backed-builtin`, and `marketplace-plugin` take `route` or `wrap`; the
  `marketplace-plugin` wrap grammar stays seam-phrasing's. A bundled skill marked
  `model-invocation-disabled` takes `suggest` only. `session-skill` takes `route`. A `defer`
  verdict takes `route` and overrides the class.
- **One owning description phrase per plugin per surface.** A sibling skill may carry a Native
  step or a suggest sentence with a same-plugin pointer. It may not carry a second phrase.

## [1.1.0] - 2026-09-11

Additive: no required part of the description phrase moves and the canonical gate token is
unchanged. One enforceability row is added, and the meaning of a store row with no baked line is
split by surface.

- **The Boundary section lands with the store row.** A non-`defer`, extraction-evidence row is
  written together with its `## Boundary` section in the component body, in the same change. The
  section is invocation-loaded, so it spends no listing budget and moves no routing; nothing the
  description-phrase gate protects against applies to it. Routing and mutation gate go in the body;
  the four-part records go in a reference file inside the same skill, linked from the section.
- **"Pending-sweep" is now phrase-only.** A row without a description phrase remains legal pending
  state. A row without its Boundary section is a problem the overlap self-check fails on (exit 1),
  so no row can be added silently unbaked. The new enforceability row is Deterministic and
  blocking: the tiers doc gives that tier no advisory grade, and the consumer gate's exit-3 pass
  is reserved for conditions this repository cannot fix by editing its own files.
- **The section must name the row's surface.** `baked.boundary_section` plus a bare `## Boundary`
  heading is not parity: a component may carry a section written for a surface with no row, and a
  component that overlaps several surfaces carries one section owing each of them a mention. The
  heading naming the surface is the preferred shape; a generic heading passes when the section
  text names the surface. Either way the name appears as a code span, so a native name that is
  also an ordinary English word is not satisfied by prose that happens to use the word.
- **Boundary-only baking may batch across plugins.** The one-plugin-per-unit sweep rule keeps its
  reason (routing and budget) and therefore keeps its scope: description phrases.
- Adopters table gains `/claude-config:audit-instructions`, `/evals:methodology`, and
  `/playbooks:fable-5`, each carrying a Boundary section for the bundled `claude-api` skill.

## [1.0.1] - 2026-08-28

Clarification patch: no required part of the description phrase moves, the canonical gate token is
unchanged, and no enforceability verdict changes. Three citations of another plugin's skill
internals become public invocations.

- **The Boundary section's worked model and both Adopters rows cited paths.** "The Boundary section"
  modeled its pattern on `(plugins/review/skills/quality-gate/context/pr.md,
  plugins/review/skills/fanout/SKILL.md)`, and the Adopters table keyed its Surface column on
  `plugins/claude-ops/skills/audit-install-state/SKILL.md` and on the same two `review` paths. Every
  one of them reaches across a plugin boundary into a skill's private tree, and one reaches a
  `context/` file, which is private under any reading.
  ADR 0018
  makes the plugin the encapsulation boundary for citation: plugins install independently, so a
  cited path can be genuinely absent, and `docs/**` names skills by slash invocation. The three
  sites now read `/review:quality-gate`, `/review:fanout`, and `/claude-ops:audit-install-state`.
  The Boundary section still shows its pattern in the fenced block immediately below, so nothing a
  reader needed from those files left the page.
- **Two of the three were standing findings.** They are `V-review-13` and `V-review-14` in
  [`docs-hygiene-sweep-unapplied-remediations.md`](https://github.com/melodic-software/claude-code-plugins/blob/9a0d6f5cf47098fa73bb4b8bb41336be1945c70e/docs/specs/docs-hygiene-sweep-unapplied-remediations.md)'s
  L4 group of 34, recorded open on 2026-08-26 and unapplied since. That roster is a point-in-time
  record and is not edited here, per its own decay rule, and re-deriving it against its own text
  test shows most of it is already closed: these two were the last open rows of its 24-row Group 1,
  twelve of the rest having been closed by #3380 itself, and its eight Group 2 rows remain. Found by
  the whole-repo
  extract-ssot sweep's encapsulation floor, which re-derived the shape rather than trusting the
  roster and reached the third site the roster did not carry.
