# Seam phrasing: presence-gated cross-plugin references

Owner doc for the shared phrasing convention every optional cross-plugin reference uses.
The design rule it implements lives in the plugin philosophy's design boundary: optional
collaboration is presence-gated with a documented fallback, and a bare unguarded
cross-plugin reference is a defect. This doc owns the *phrasing shape*; the philosophy owns
the *rule*.

## The shape

Every optional reference to another plugin's skill carries, at the reference site:

1. **The gate** is an explicit availability condition on the invocation:
   "invoke `/other-plugin:skill` when it is among the available skills (enabled)" or an
   equivalent "when `/other-plugin:skill` is among the available skills" clause. Available
   means enabled, not merely installed: a plugin can stay installed while it is off
   ([Install and manage plugins](https://code.claude.com/docs/en/discover-plugins#manage-installed-plugins)),
   for example after a plugin profile switches it off, and the reference then takes its
   fallback. The gate names the plugin, never the marketplace (marketplace-qualified IDs
   never appear in reusable content outside install-recipe sites and the third-party
   route-row fields the carve-outs below name).
   For a user-only target (`disable-model-invocation: true`), the Skill tool cannot reach it
   and its description is not in context
   ([Control who invokes a skill](https://code.claude.com/docs/en/skills#control-who-invokes-a-skill)),
   so the skill itself never shows as available. The sentence is "tell the user to run
   `/other-plugin:skill` when the `other-plugin` plugin is enabled", and the plugin counts as
   enabled when another of its skills is among the available skills
   ([evidence](#hand-off-phrasing-measured)).
2. **The fallback** is what the skill does instead, stated in the same sentence or the one
   adjacent: degrade to a bundled capability, record into the artifact at hand, or report
   the missing optional capability clearly. "Skip silently" is not a fallback.
3. **Ownership framing.** When the collaborator owns a concern (a glossary, a tracker
   seam, a stage skill), the reference says what it owns so the fallback's scope is
   evident. Descriptive ownership tables need no gate when every invocation site nearby is
   gated; the gate belongs where the invocation is instructed.

### Install-recipe carve-out

An install-recipe site, the lines a skill prints so an operator can install an optional
plugin themselves, is the one place a marketplace-qualified ID belongs, because the
commands do not resolve without it: the operator has to add the marketplace before
`claude plugin install <plugin>@<marketplace>` can run at all.

The carve-out is scoped to that recipe text and nothing else. Element 1 is unchanged for
gates: an availability condition still names the plugin alone, because a gate asks whether
a capability is present, not where the operator would obtain it. A skill that prints a recipe
therefore carries both shapes, a bare-plugin gate and a marketplace-qualified recipe beneath
it. The recipe is printed for the operator to run, never executed for them; the plugin
philosophy's setup contract owns that rule and this carve-out does not relax it.

### Route-row detect carve-out

A route row's `detect` that names a third-party plugin and, for a third-party `kind: plugin` row,
its `id` carry `name@marketplace`, as the [routing-as-data](routing-as-data.md) doc sets; our own
marketplace's detects and ids stay bare. A route row is data a detector matches, not prose, so
this carve-out leaves the gate rule above unchanged.

## What this convention is not

- Not for hard requires: a plugin genuinely broken without its collaborator declares the
  native manifest `dependencies` entry instead, and needs no gate phrasing.
- Not a tool-availability check: probing for a CLI or MCP tool at runtime is the
  prerequisites-and-failure-behavior rules' territory.
- Not install-state text: lines that report or change what is installed (plugin sync and
  install steps, install recipes, eval fixtures that describe a setup) are not gates and keep
  their installed wording.

## Cross-marketplace install uplift (carve-out, 2026-09-01)

A wrapper skill whose deliverable is getting a plugin from another marketplace installed
may emit that plugin's marketplace-qualified install commands
(`/plugin install <name>@<marketplace>`) in its own content. The no-marketplace-qualification
rule above exists so reusable references stay portable across marketplaces that re-host a
plugin; an install command targeting a foreign marketplace has no unqualified form, so the
qualification is the content, not a leak. Bounds:

- The carve-out covers install-uplift text (commands, the `dependencies` manifest
  entry's documented error paths, scope guidance) plus the wrapper's own
  identity-bearing references: a provenance-based presence check reading the
  marketplace-qualified install record, a README provenance section, and eval
  expectations that assert the qualified command. Routing gates still name the
  plugin, never the marketplace.
- Fleet seam audits treat a marketplace-qualified ID outside install-uplift content and the
  route-row carve-out as a violation, unchanged.

## References to Claude Code's own surfaces

A component of ours can overlap a built-in command, tool or agent, or a bundled or
session-provided skill. The reference then follows these rules:

- **Never say that the surface is present or absent.** Settings, plan, platform and host can each
  remove it. Say what to do when it `resolves in this session`: the model checks its own listing.
- **Say which job goes where.** For a surface the model can start, the description may carry one
  clause: `When the <class> <name> <noun> resolves in this session, prefer it for <its job>; this
  skill for <ours>.` The class is bundled, built-in, plugin-backed built-in or session-provided.
  For an agent of ours, the routing goes on the skill that dispatches it. Adding such clauses across
  plugins needs its own go from a person, one plugin per pull request.
- **Keep the decision in the component**, in a `## Boundary` section: each surface as a code span,
  the routing, and what each one writes. Our probes stay in a file of the same skill, because an
  installed plugin cannot read this repository.
- **Suggest a surface that only a person can start, and never run it.** `If /<name> is available in
  your session (<basis>) and native suggestions are on (<config pointer>), run it for <job>.` The
  plugin declares a `native_suggestions` option, and the skill body holds
  `${user_config.native_suggestions}`, or the model never sees the value.
- **Suggestions are `off` by default** (owner decision, 2026-12-22), and `off` shows nothing, not
  even a note. `context-budget` keeps `on`, because its suggested commands are the answer the
  person asked for; `planning` uses `auto`, so each skill picks. With the value `on`, an unattended
  run writes `Withheld suggestion (unattended): /<name>` and never asks.
- **A native surface run as a step of ours** gets a `## Native step: <name> (<class>)` section:
  check that the name is the native one, pass an explicit scope, compare what changed, and report a
  skip with its reason. One that writes may be a step only where our skill's own job is to write the
  same thing, and never runs under `--unattended`.

### Keep or retire an overlapping component

When Claude Code ships something that overlaps a component of ours, the owner decides to keep or
retire ours; a run only recommends. Ask in order, about the native surface and from the settings of
the repository that uses the component: does it keep the pull request contract, does it keep merge
authority where the rules put it, does it bill nothing that was not opted in to, and is it
available on the plan in use?

- A different job: keep both, and say which job goes where.
- The same job, and it fails the first or second test: keep ours, with that test as the reason.
- The same job, but gated, billed or missing on some plans: prefer the native surface, and ours
  stays as the fallback. Do not wait until everyone can use it. When only this repository uses
  ours, ask the owner before routing to a billed one.
- The same job, and it passes all four: prefer the native surface, and retire ours when it does
  nothing more.

## Hand-off phrasing measured

The hand-off phrasing eval (#11959) compared three hand-off sentences:

- A: the gated token in prose, "invoke `/plugin:skill`" followed by the installed-ness
  parenthetical the gate used before it became an availability condition.
- B: the same token "via the Skill tool".
- C: `Call the Skill tool with "plugin:skill"`.

<!-- literal-ban: allow model-version false-positive: historical A/B experiment records exact measured model versions -->
It ran on Claude Code 2.1.316 with Opus 5.5, on one fixture plugin per arm that differed only in
the hand-off sentence: 9 model-invocable cases, 3 runs each. Every arm handed off in 27 of 27 runs,
<!-- literal-ban: allow model-version false-positive: historical A/B experiment records exact measured model versions -->
and Sonnet 5.5 gave the same 27 of 27 for A and C. For a user-only target, A and "tell the user to
run `/plugin:skill`" each named the command in 9 of 9 runs with no Skill call.

No arm beat A, so the gated token stays in prose. The measurement did not cover the gate's
availability wording, only where the token sits. The fixture skills are short, so the result does not
cover a hand-off deep in a long skill body. The user-only tie goes to "tell the user to run", the
wording element 1 of the shape sets with its gate, since the Skill tool cannot reach a user-only
skill.

- **As of**: 2026-11-01.
- **Recheck trigger**: the next model release, or a Claude Code release that changes how the Skill
  tool resolves a `/plugin:skill` token or reaches a user-only skill.

## Conformance

Fleet audits check dim-11-adjacent seam phrasing against this shape: gate present, fallback
stated, no marketplace qualification outside an install-recipe site or the fields the route-row
carve-out names. A site conforms when it carries all three elements at each instructed
invocation. A gate still written as an installed-ness condition does not conform: it moves to
the availability wording above.

## Named readers

- `.github/scripts/upstream-apply-changelog/upstream-apply-changelog.mjs`, `docs/conformance-dimensions.md`
- `docs/contracts/pre-pr-ordering/README.md`, `lib/references/loop-lane/consumers-table.md`, `lib/references/candidate-handoff.md`
- `plugins/plugin-quality/skills/audit/scripts/collect-standards.sh`, `plugins/discovery/skills/explore/reference/ecosystem-discovery.md`
