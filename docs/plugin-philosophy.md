# Plugin philosophy

## Contents

- [Design boundary](#design-boundary)
- [Naming](#naming)
- [Skills are processes](#skills-are-processes)
- [Native-first](#native-first)
- [Component stances](#component-stances)
- [Two-lane convention posture](#two-lane-convention-posture)
- [Configuration ownership and scope](#configuration-ownership-and-scope)
- [One owner per value](#one-owner-per-value)
- [Setup is explicit and repeatable](#setup-is-explicit-and-repeatable)
- [Prerequisites and failure behavior](#prerequisites-and-failure-behavior)
- [Convention registry](#convention-registry)
- [Cross-platform contract](#cross-platform-contract)
- [Evidence and validation](#evidence-and-validation)
- [Instruction economy](#instruction-economy)
- [Fresh-eyes checkpoints](#fresh-eyes-checkpoints)
- [Delegation mechanics](#delegation-mechanics)
- [Authoritative references](#authoritative-references)

This is the durable design policy for plugins in this marketplace. The
[plugin artifact protocol](plugin-artifact-protocol.md) defines the shared artifact contract used by
lifecycle plugins.

## Design boundary

A plugin is a reusable, independently useful vertical slice of one cohesive capability. It must work
outside the repository and organization that produced it. Publisher metadata may identify its source;
runtime behavior must not depend on publisher names, organization-specific environment variables,
repository names, absolute machine paths, or an undocumented consumer layout. `melodic-software/standards`
`standards/engineering/shareable-artifact-design.md` owns the artifact-agnostic form of this
doctrine: consumer-agnostic behavior, externalized consumer-varying configuration, consumer tiers,
explicit adoption. This document specializes it for Claude Code plugins and adds only what is
plugin-specific. A consumer's languages, frameworks and tools vary per consumer too, so shipped
skills carry no ecosystem-specific examples. [Hardcoded consumer specifics](#hardcoded-consumer-specifics)
states that rule and routes the machine-path and layout half to the audits that check it.

**Org-agnosticism** names the publisher half of that boundary, and it governs *tokens in shipped
content*, not only runtime behavior: the publishing organization's name, its marketplace id, its own
repository names, and publisher-prefixed configuration keys do not appear in a plugin's skill, agent,
or schema content. One use is sanctioned: a citation that *names a source rather than a target the
plugin acts on*, whether a documentation URL or a reference to this marketplace's own
published docs outside any plugin's `skills/` folder, cited for a reader to consult; a skill in
another plugin is cited as the encapsulation rule below says
([Configuration ownership and scope](#configuration-ownership-and-scope)). Whether that sanctioned citation is forfeited turns on the
target's owner: a skill instructed to fetch, poll, or write a **publisher-owned** file has made the
publisher a runtime dependency and is not conforming. A third-party documentation URL creates no such
dependency, so fetching one does not forfeit the citation. This rule reaches publisher-owned targets
only. For publisher-owned targets, distinguishing
an instruction to fetch from a citation offered for a reader remains genuinely hard, and this
statement does not settle it.
(`plugin.json` publisher metadata sits outside
this rule entirely, being neither skill, agent, nor schema content. Identifying the source is what
the manifest is for.)

A git config **vendor section that is not a publisher name** is the git-native place for a
convention any `git config --get` consumer must be able to read. We name such a section so it
collides with neither Git's own variables nor other popular tools', and document it. Pointer: for
third-party tool variables, see
[git-config(1) Variables](https://git-scm.com/docs/git-config#_variables). Git already owns
`worktree.*` (`worktree.guessRemote`, `worktree.useRelativePaths`; Pointer:
[git-worktree(1) Configuration](https://git-scm.com/docs/git-worktree#_configuration)), so a
placement key cannot live there. Popular tools typically name the section after the *tool* (`ghq.root`,
`git-town.*`, `lfs.*`, `wt.basedir`, `delta.*`, `hub.protocol`); a publisher-named key (`melodic.*`)
is still an org-agnosticism defect, and a plugin-named key (`source-control.*`) still couples
consumers to this marketplace's plugin identity. The worktree-placement key is therefore a
capability section that collides with neither Git nor those tools: `worktreeroot.path`
([worktree-root convention](../plugins/source-control/reference/worktree-root-convention.md)). This ruling is git
config vendor sections only; it does not bind publisher-prefixed environment variables
(`MELODIC_*`), marketplace ids, or organization names in skill content.

Like the setup contract below, **this is a normative target, not a description of the fleet**.
Enforcement is the token classes in `scripts/org-agnosticism-tokens.txt`, one data file. Every
site either reads it or is a documented narrowing/extension of it:

- **fleet-id / fleet-key**: marketplace id, publisher infra repo path, and `MELODIC_*` keys, across
  plugin skill/reference `.md` and `lib/references/` `.md` (`scripts/validate-plugin-contracts.mjs`).
- **setup**: setup-skill files must not bind to a marketplace name (same validator).
- **autonomy**: a stricter extension covering the bare organization name and fleet repo names,
  scoped to the `autonomy` plugin (`plugin.json` `author` remains exempt).
- **github**: this plugin's markdown only, with its own extra tokens.
  `plugins/github/github.test.sh`'s "agnostic conformance" check is that extension, a sibling of
  that file's D4 zero-vendored-knowledge sweeps, not one of them. The validator fails if that
  test file is missing while the plugin exists, or if its regex drifts from the `github` class.
  An unknown class name in the token file is a hard error.
- **repository path**: an extension outside the token file. An `<org>/<repo>` token or
  `<org>.github.io/<repo>` URL in a tracked text file under `plugins/`, agent and schema content
  included, fails unless its line is a `Pointer:`, `Basis:` or `As of` citation, it links into this
  repository's own pages, it is the `marketplace add <org>/<own repo>` install command, or a counted
  entry with a reason in `scripts/org-repo-tokens-allow/<plugin>.tsv` covers it
  (`scripts/check-org-repo-tokens.sh`). Not scanned: each plugin's `CHANGELOG.md` and
  `.claude-plugin/plugin.json`, `*.test.*` and `test_*.py` files, and anything under an `evals/`,
  `tests/`, `test/` or `fixtures/` directory.

Outside the repository-path class, agent content, schema files, and a fleet-wide bare organization name are **not gated**. That is a
deliberate narrowing of enforcement to the classes above, so a green build does not mean these
were checked.
The independent `portability-lint` job stages a related publisher-token class in
`scripts/skill-portability-tokens.txt`; if that class activates it must consume or align with
`org-agnosticism-tokens.txt` rather than invent a third set. CI enforces that alignment via
`scripts/check-publisher-token-alignment.sh`.

Keep plugins horizontally decoupled:

- A plugin owns its skills, hooks, agents, scripts, dependencies, and state.
- It never imports files from a sibling plugin or discovers another plugin's installation directory.
- Cooperation uses a documented public interface: an artifact contract, an explicit invocation
  argument, or an optional namespaced skill invocation.
- Native manifest `dependencies` are reserved for hard requires: a plugin genuinely broken without
  its collaborator. Optional collaboration stays presence-gated with a documented fallback. When
  the fallback runs, the skill says once which plugin it would use and what that plugin would add,
  so the user can install or enable it. The first versioned dependency brings a release-tag step with it.
  - **Pointer**: when a plugin here gains its first versioned dependency, read
    [release a plugin that others depend on](https://code.claude.com/docs/en/plugins/dependencies#tag-plugin-releases-for-version-resolution)
    for who tags which repository, and
    [create a release tag](https://code.claude.com/docs/en/plugins/dependencies#create-a-release-tag)
    for the tag name and the command that makes it, live.
- Every plugin remains useful alone. If an optional collaborator is not enabled, use a documented fallback
  or report the missing optional capability clearly.
- Every cross-plugin reference is therefore either declared (the `dependencies` array above, which
  Claude Code installs automatically) or guarded behind an "if enabled" check with the documented
  fallback. A bare unguarded cross-plugin reference is a defect.

This follows Claude Code's own distinction between standalone configuration and plugins: this
marketplace ships plugins because it distributes versioned capability to other people and projects.
Pointer: for when to use a plugin rather than standalone configuration, see
<https://code.claude.com/docs/en/plugins/overview#decide-whether-you-need-a-plugin>. Namespaced
skill invocations are part of that isolation, not an implementation detail.

Package one plugin per cohesive concern: `plugins/<name>` stays flat, and categories live only in
`marketplace.json`. Split a skill only on distinct discovery intent, never per subcommand (each skill
adds an always-loaded listing line), and prove trigger continuity with routing evals. A plugin
sourced upstream ships an update or drift check.

### Hardcoded consumer specifics

The rule is the first paragraph of [Design boundary](#design-boundary): no runtime dependence on one
machine's paths, one organization's repository names, or an undocumented consumer layout. A value
that varies per environment, operator, or consumer belongs in the consumer's own config layers
(`melodic-software/standards` `standards/engineering/shareable-artifact-design.md`,
"Externalize what a consumer may decide"). One consumer's setting never removes an option other
consumers can turn on: the plugin keeps the option and its default, and the consumer's own settings
hold their choice. This subsection is the doctrine owner; component-scoped
audits cite it instead of restating the rule:

- `plugin-quality:audit` recurring-concerns (per-component detection cues).
- `coupling:reduce` remediation catalog (code and document altitude).
- `harness-config:audit-permission-grants` (concrete home paths in permission grants only).

**No ecosystem-specific examples.** A shipped skill body or reference file carries no example tied
to one language, framework or tool: no code sample written for one stack, and no link to one tool's
documentation. Such examples change with the stack they show, every change becomes our
maintenance, and a sample reads as a choice the skill made for the consumer. A skill states its
rule in ecosystem-agnostic terms and resolves the specifics at run time: from the consumer
repository's and organization's own rules, conventions and agent instructions, which override or
enrich the skill, and with `/discovery:research` for the current idiomatic form when the repository
does not settle it. The order is the [ecosystem-resolution contract](../lib/references/ecosystem-resolution-overview.md)
and the skill standard's
`/playbooks:skill-authoring`'s "Stack-specific tools" criterion;
this rule restates neither. Detail that must persist between runs goes into the consumer's
configuration first; only where configuration cannot express the difference does the skill
generate a repository-specific skill in the consumer repository, as `/app-control:map` generates a
control skill (the skill standard's "Config before a generated skill"). Three things stay:

- a tool name the skill's own behavior depends on detecting, such as a manifest, lockfile or
  config file it looks for;
- the [kept classes](../lib/references/ecosystem-resolution-overview.md#what-may-name-an-ecosystem) in the
  ecosystem-resolution contract, such as executed adapters and security and safety floors;
- links to the platform a skill runs on or the provider behind its adapter, which
  [skills and agents review rules](review/skills-and-agents.md) requires.

A link to one ecosystem's tool documentation is not a sanctioned citation in a skill body or
reference file.

## Naming

A skill name is an imperative verb phrase; the plugin namespace supplies the object
(`/machine-health:audit`, `/source-control:commit`). Names compose into instruction sentences, such as
"/discovery:explore the module, then /planning:interview the cache", and one grammar keeps every
name in the marketplace predictable. This is a deliberate, documented deviation from the official authoring
guidance's gerund preference. We read that guidance as allowing action-oriented names and as
asking above all for one consistent pattern within a skill collection, which is what this section
supplies. Neither the guidance nor the Agent Skills specification requires one form, and Claude
Code validates no naming form (our probe: `claude plugin validate` 2.1.263 passed a non-conforming
name on 2026-09-10).

- **Pointer**: for skill naming, see
  <https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices#naming-conventions>
  and <https://agentskills.io/specification#name-field>.
- **As of**: 2026-09-10
- **Recheck trigger**: the guidance's list of names to avoid changes, the specification's example
  names change, or `claude plugin validate` starts rejecting a form.

Name a plugin and its units by this precedence, where an earlier rule wins on conflict:

1. **Semantic accuracy, zero confusion.** The capability is unambiguous from the name; qualify an
   overloaded generic term (a bare `audit` is ambiguous beside other plugins' audit skills).
2. **Official docs and ecosystem precedent.** kebab-case, no spaces; the namespace is the plugin's
   own `name` (not the marketplace name); mirror established Claude Code patterns.
3. **Explicit naming.** A domain-noun plugin name; no noise suffix (`-plugin` / `-tool` /
   `-helper`); no unit-type suffix (`-hook` / `-skill`) unless the suffix distinguishes the unit
   from a sibling that would otherwise share its name; names track their semantic scope.

The namespace (plugin `name`) is a noun, never a bare verb: a gerund for an activity domain
(`planning`, `debugging`, `testing`), a plain noun for a subject domain (`source-control`,
`architecture`, `work-items`). The noun must be true of every skill under it. A branded name
signals a tool-scoped plugin and a plain domain noun a tool-agnostic one; no marketplace separates
plugins by tool scope, so tool scope is never a structural split. Generic skill leaves (`help`,
`list`, `update`) are safe under namespacing: the overloaded-term caution governs plugin identity,
not a namespaced leaf.

Verb meanings are fixed:

| Verb | Contract |
|---|---|
| `audit`, `scan` | Read-only findings report. Mutation only behind an explicit user override such as an autofix argument, never on bare invocation; safety qualifiers may narrow what an override touches. |
| `check` | Deterministic pass/fail gate. |
| `clean`, `tidy`, `fix` | Mutates the target. |
| `realign` | Consumes a findings artifact a sibling `audit` produced and drives the human-gated realignment it recommends; never re-judges the surface itself. Mutation only behind explicit per-item user acceptance, never on bare invocation and never under a blanket approval. |
| `setup` | Configures the plugin for a consumer, per the setup section below. |
| `update` | Refreshes vendored upstream material. |

When a bare verb would collide with or under-specify against a sibling in the same namespace, a
topic qualifier follows the verb with a hyphen (`audit-noise` beside `audit-encapsulation`,
`scan-todos` under `work-items`); the verb keeps its fixed meaning from the table.

A name is one verb phrase for the skill's one job. A joiner ("and", "or", "in") breaks that rule
when it sits between two verbs naming two steps (`tune-and-harvest`), because a joined name
describes the person's workflow around the skill rather than what the skill does. A joiner that
names no second step keeps the name: `in` before a place (`continue-in-background`), or `or`
between alternatives the skill itself weighs (`reuse-or-replace`).

`/name:name` doubling is a naming defect, not an idiom: one of the two names is failing at its job,
the namespace not naming the domain or the skill not naming its action. Fix it by, in preference
order: rename the skill to its real action verb; rename the plugin to its domain noun; decompose,
when the single skill hides distinct discovery intents (the split rule in
[Design boundary](#design-boundary)). Two
echoes are honest naming, not doubling, and are accepted: **root-echo**, where the domain's core
action shares the domain's root word (`implementation:implement`, `code-tidying:tidy`,
`work-items:work`), and **wrapper-echo**, the single-skill vendor-CLI wrapper exception below
(`firecrawl:firecrawl`, `playwright:playwright`). A vendor-CLI plugin that decomposes into several
skills names them after the vendor's own CLI verbs, which the consumer already knows:
a playwright decomposition would name a `test` skill after `npx playwright test`, and a firecrawl decomposition would use
`scrape` / `crawl` / `map` per `firecrawl-cli`. While it remains a single-skill router,
wrapper-echo applies instead.

Nouns are reserved for knowledge routers (`principles`, `methodology`) and lifecycle-object routers
(`worktree`, `pull-request`). Five further documented exceptions: a single-skill vendor-CLI wrapper
repeats its tool name (`firecrawl:firecrawl`); a knowledge router named by
its method's own literature term keeps that term when renaming would destroy recognized craft
vocabulary (`songwriting:object-writing`, `meter-prosody`, `song-form`, Pattison's terms); a
playbook router named by its source keeps the source's own identifier, because provenance is the
content's identity (`playbooks:boris`, `playbooks:fable-5`: one scheme, person or model alike);
and an object-pronoun qualifier is kept when the skill's defining boundary is that the object under
test is the user themself (`education:quiz-me`: the `-me` distinguishes quizzing the human on
completed work from teach's in-workspace content quizzing, where a bare `quiz` would under-specify
the object the grammar normally delegates to the namespace); and an upstream utterance-interjection
is kept when the skill is a port whose typed phrase is the mechanism, the user's own words at the
moment of use, and the upstream name carries cross-repo muscle-memory parity
(`discipline:wait-what`, the lost reader's literal interjection; an imperative paraphrase destroys
the zero-translation recall the command depends on precisely when its user is, by definition, lost,
and orphans users arriving from the upstream repo). The recorded `bro` decline stands: `bro` asked
for a second entry carrying nothing but `wait-what`'s argument, for a capability this marketplace
already shipped three times over, which is the blanket sanction the closing rule forbids.
Every exception is an entry on this list, decided per name. A name class is never
blanket-sanctioned.

Sibling skills sharing a base concept put the base first (`design`, `design-handoff`, `implement`,
`implement-dispatch`), so prefix typeahead, which groups by leaf name, and sorted listings group the
family. A standalone skill keeps natural English order (`batch-simplify`, `quality-gate`). A
structural variant earns a new sibling name; a depth or intensity variant takes an argument, never
a sibling. **A heavier execution tier is a depth variant whenever the base skill can select it at
runtime from its main-context entry,** even when the tier needs tools a dispatched context lacks
(the `Workflow` tool): the base skill's main-context half chooses the tier before it dispatches,
and a dispatched run of the base skill never selects it. So the tier is a `deep` argument or an
automatic choice inside the base skill, never a `-deep` sibling, as in `/discovery:explore`,
`/discovery:research`, `/discipline:do-your-research` and `/discipline:recheck-against-upstream`.
Only a tier no entry point of the base skill can reach earns a sibling, and none does today.

A plugin skill declares no frontmatter `name`: its directory is already the name the skill is
documented and invoked by. Declare `name` only to take the bare `/<name>` alias deliberately, and
only with the value the directory already carries.

- **Pointer**: when deciding whether to declare `name`, fetch
  <https://code.claude.com/docs/en/skills#frontmatter-reference> and
  <https://code.claude.com/docs/en/skills#how-a-skill-gets-its-command-name> live.

A `name` that *differs* from its directory is out of bounds here, because
`scripts/check-skill-leaf-names.sh` derives every leaf from the directory, and a divergent `name`
would desynchronize the cross-plugin collision registry from the commands that actually resolve.
That is why `skill-quality`'s check 1 fails a divergent `name` and only warns on a redundant one.
Never degrade a name to dodge a built-in command or a skill at another level: we rely on the plugin
namespace to keep a plugin skill's command distinct. The catalog's historical dodge names
(`quality-gate`, `fanout`, `batch-simplify`) stand or evolve on their own merits, not out of
collision fear. The one residual caution is model-side: avoid a skill leaf name *identical* to a
bundled skill's (auto-invocation ambiguity when the model matches descriptions); similarity alone
is fine.

- **Pointer**: when a skill name matches a built-in or another level's skill, fetch
  <https://code.claude.com/docs/en/skills#resolve-skills-that-share-a-name> live.

Resolution settled, **display** follows from it. We rely on a plugin skill keeping its plugin
prefix in autocomplete whether or not it declares `name`. A version-dependent display quirk for a
`name` that carries the plugin's own prefix is moot under this doctrine, because the only
sanctioned value is the bare directory name.

- **Pointer**: for the autocomplete fix, see the
  [changelog entry 2.1.216](https://code.claude.com/docs/en/changelog#2-1-216); for the prefixed-`name`
  quirk, see <https://code.claude.com/docs/en/skills#how-a-skill-gets-its-command-name>.
- **As of**: 2026-08-31
- **Recheck trigger**: a fetch of the changelog or the skills page no longer matching this record.

The rest is observed in the client rather than documented
(2.1.225): the picker labels a row with the command it resolves, `/planning:plan` prefix and all,
and appends a bare alias in parentheses only when what you typed prefix-matches that alias, so a
skill declaring no `name` never renders the stuttering `/plugin:skill (skill)`. Re-observe before
relying on the parenthetical; the labeling itself follows from resolution and is the stable part.
Origin is spelled out again in the description: a plugin skill
renders as `(<plugin-name>) <description>`, a personal skill as `<description> (user)`, a project
skill as `(project)` or `(project, gitignored)` depending on whether it came from shared or local
settings, and a built-in, bundled, or MCP entry carries no marker at all. So a leaf name shared
across plugins is unambiguous to *invoke* and to *read*: its prefix distinguishes it in both
columns. Never rename to buy display uniqueness; spend the effort on the description's first clause
carrying the distinguishing object, since that column is what a reader actually scans.

## Skills are processes

A skill states the goal, what Claude cannot infer, and what finished work looks like, with steps in
order only where order matters. It is named for its verb ([naming](#naming)). The artifacts it writes and the external tools it drives sit behind
ports and adapters: the skill body names the step (render the frames, encode the film), and an
adapter does the work. Every port has a native default adapter, one the plugin ships, so the skill
works with nothing else installed; any other adapter is optional collaboration, presence-gated per
the [design boundary](#design-boundary).

An interface, a contract several adapters implement, exists only where two adapters exist or are
named. Until then the port is one function with one home and one signature, which is enough to add
the interface later without a rewrite.

Worked example: in `animation`, render is the one port with an interface (`render.py --backend`,
`native` by default, the adapter recorded in `render.json`), because HyperFrames and Remotion are
named second adapters. Decode and encode each have one home and one signature, and no interface.

## Native-first

Prefer a built-in native mechanism over any custom extensibility point: `userConfig`, a native
component type, a native lifecycle event. Build custom only on genuine misfit, and document the
misfit where the custom mechanism lives.

Built-in-first is a gate on every customization point, not a preference. Before building
any custom configuration, a YAML concern file or a bespoke interface, first verify against the *current*
official Claude Code plugin documentation that no native mechanism (`userConfig`, a built-in
per-repo settings file) can host the need; the platform moves, so re-fetch
the documentation rather than trusting memory or an old summary. A custom extensibility point is the
fallback only where the built-in surface genuinely cannot support the need.

Adoption gate, applied per mechanism: adopt a native mechanism when it

1. fills a real existing gap, never adopted for novelty;
2. is stable and works cleanly, so experimental or immature features wait for maturity and are
   re-verified against current docs before each fleet audit; and
3. meets repository standards.

Never custom-build what a fitting native mechanism already covers; retire the custom channel when a
native one matures into fitness. For a component that overlaps one, apply the
[keep or retire tests](../lib/references/seam-phrasing.md#keep-or-retire-an-overlapping-component).

A mod is the native in-process surface. When a behavior needs session events, a context line Claude
reads beside a tool result, or something drawn in the interface, choose a mod over a status-line tee
or a settings hook that reads a file another script wrote and injects it. Converting an existing
plugin follows [ADR 0052](adr/0052-adopt-claude-code-mods.md): the mod must match every behavior of
what it replaces.

### Recorded gate runs

Platform surfaces the gate has been run against, one per row: our verdict and reason in our words,
the surface link (to the section the reason rests on), the as-of date, and the recheck trigger. No row
restates the page. Defer and decline are results, not omissions; the trigger, never the date, is what
obliges re-deriving a row.

| Surface (pointer) | Verdict | Decision and reason | Recheck trigger | As of |
|---|---|---|---|---|
| [Run agents in parallel](https://code.claude.com/docs/en/agents#choose-an-approach) | Adopt, as a citation | The upstream comparison of every way Claude Code runs multiple agents: subagents, agent view, agent teams, dynamic workflows. Adopted as the [dispatch ladder](#dispatch-ladder)'s canonical index and cited there, never restated, so the menu an author chooses from cannot go stale inside this file. | The page adds or drops a parallelism surface. | 2026-08-10 |
| [Feature availability](https://code.claude.com/docs/en/feature-availability) | Adopt, as a citation | Per-feature availability by model provider and subscription plan, the canonical input to the [cross-platform contract](#cross-platform-contract), cited there. We read its "platform" sense as the *provider* platform, never the host surface a consumer runs in; that axis is [Platforms and integrations](https://code.claude.com/docs/en/platforms), a separate row below. Copying it is barred by [evidence and validation](#evidence-and-validation): a provider matrix is exactly the volatile table that rule names. | A plugin proposes narrowing its platform support. Re-fetch the matrix then, never trust a restatement. | 2026-08-10 |
| [Agent teams](https://code.claude.com/docs/en/agent-teams#limitations) | Defer | Fails gate 2 and stops there: the feature is marked experimental and is off unless `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` is set, and its stated limitations cover nesting and resume. Defer rather than decline: the gap question stays open while the surface is opt-in and churning, and no plugin may depend on a team meanwhile. | The page drops the experimental warning or the `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` requirement. | 2026-08-10 |
| [Cross-session messaging](https://code.claude.com/docs/en/cross-session-messaging#when-to-use-cross-session-messaging), [availability](https://code.claude.com/docs/en/cross-session-messaging#availability) | Decline | Fails gate 1: we read the channel as one between sessions a person starts and steers, not a worker a skill dispatches. Re-derived 2026-10-01 after the provider leg of the prior trigger fired: same-machine messaging now reaches every provider, so portability no longer bars a same-machine rung, but gate 1 holds the verdict on its own. | The page stops scoping the channel to sessions you steer yourself, or a plugin surface (a manifest field, skill frontmatter, or a tool a skill may call) gains a way to start and address a session. | 2026-10-01 |
| [Sessions](https://code.claude.com/docs/en/sessions#what-a-resumed-session-restores) | Decline | Fails gate 1. Resume restores the prior conversation in full, which is the authoring story the [inline-template conventions](#inline-template-conventions) exist to withhold, so it is the opposite of a fresh-eyes rung rather than a missing one. A human session-management surface with no plugin-authoring interface. | `sessions` grows a plugin-facing interface: a manifest field, a tool, or skill frontmatter. | 2026-08-10 |
| [Platforms and integrations](https://code.claude.com/docs/en/platforms) | Adopt, as a citation | The upstream index of every host Claude Code runs in, covering CLI, Desktop, VS Code, JetBrains, web, and mobile, plus the integrations beside them. Adopted as the [cross-platform contract](#cross-platform-contract)'s canonical input for the host axis, which the already-adopted [feature availability](https://code.claude.com/docs/en/feature-availability) does not carry: that page's axes are provider and plan, scoped to what runs locally. The host axis matters because a host can withhold the plugin system outright rather than one capability: Desktop sessions in WSL 2, the mobile app, Desktop's Cowork tab, and the VS Code extension each limit plugins, terminal-only commands, or skills relative to the CLI, so a skill this fleet ships may simply not be reachable there (read each host's page from the index for the specifics). None of those four is restated in the contract. Only the rule they establish is. | `platforms` adds or drops a host, or `feature-availability` grows a host-surface axis, which would make this citation redundant. | 2026-08-10 |
| [GitHub Enterprise Server](https://code.claude.com/docs/en/github-enterprise-server#plugin-marketplaces-on-ghes) | Decline | Does not fail gate 1 by subject: it is a real plugin-distribution surface, and the only page in this run that names one. It fails on need. Nothing in this repo documents a GHES-hosted mirror or fork of this marketplace, and no README anywhere ships a full-git-URL install path, the form GHES requires. Every install path a plugin README gives is `owner/repo` shorthand (`github`, being marketplace-agnostic, uses the placeholder `<marketplace-owner>/<marketplace-repo>`), which we treat as resolving to github.com, correct for this marketplace, and the one place the finding could bite: a consumer redistributing the `github` plugin from a GHES-hosted marketplace would follow that README and silently resolve to github.com instead of their own host. Otherwise the GHES-specific obligations land on a consumer running their own instance, not on this marketplace: full git URL, `extraKnownMarketplaces` pre-registration, `hostPattern` allowlisting. | This repo documents a GHES-hosted mirror or fork, or any README gains an install path that is not `owner/repo` shorthand, a full git URL being the form that means a non-github.com host is in play. Also fires if `plugins/github/README.md` starts naming a concrete GHES-hosted marketplace. | 2026-08-10 |
| [Ultrareview](https://code.claude.com/docs/en/ultrareview#run-ultrareview-non-interactively), [pricing](https://code.claude.com/docs/en/ultrareview#pricing-and-free-runs) | Decline | Fails gate 1 for automated dispatch. Re-derived 2026-10-01 after the prior trigger fired (a non-interactive entry point now exists): each run is metered, and we read the page as treating the person who starts a run as the one consenting to its billing, so no skill may launch one on its own, and a person stays free to run it. Owner rule, 2026-12-02: run it by hand only, within the free runs, never as a routine step. Nor is `review:fanout` a custom rebuild of it that Native-first would retire: fanout normalizes many in-session finding producers into one ranked report, where this is one consented cloud run. | The page lets a run that Claude starts count as consent to its billing, or runs stop being metered. | 2026-10-01 |
| [Chrome](https://code.claude.com/docs/en/chrome) | Decline | Fails gate 1: a consumer-installed browser integration the platform ships itself, so a plugin has nothing to declare here and must not rebuild automation the platform already ships. Recorded rather than dismissed because the page only *looked* cited: the repo's sole reference is a `docs/en/browser` URL that now returns 404, inside `plugins/playbooks/skills/boris/vendor/upstream-skill.md`, a verbatim upstream baseline kept for drift detection, which is why it is deliberately not hand-edited here. | A plugin proposes shipping browser automation, or `/playbooks:update` refreshes the boris baseline and the stale slug persists. | 2026-08-10 |
| [Mods](https://code.claude.com/docs/en/plugins/mods/overview) | Adopt | A mod is a plugin whose hooks run as functions inside Claude Code. Adopted for Claude-Code-native UI and telemetry surfaces under capability governance in [ADR 0052](adr/0052-adopt-claude-code-mods.md), enforced in CI by the [mod gate](../lib/references/mod-authoring.md#the-mod-gate), replacing a 2026-09-19 Defer. Re-derived 2026-10-02 at Claude Code 2.1.288: the official docs now cover mods, with no early-access warning on any of the ten pages, and mods are on by default, so two of the three gate-2 reasons are gone. One of the original five go criteria still fails as written and no longer gates: the instability line remains in `mods/README.md` and the 2.1.288 types header, rechecked on every pin bump. [#92533](https://github.com/anthropics/claude-code/issues/92533) was closed as completed on 2026-11-15 ("Fixed in Claude Code 2.1.288"), and the Windows reproduction (E2) no longer reproduces at 2.1.334, so criterion 3 holds ([experiments.md](upstream/claude-code-mods/experiments.md#e2-does-a-passthrough-bash-toolcall-hook-break-worktree-isolation), 2026-12-01). | Any pull request bumping the `@anthropic-ai/claude-code` pin (verify a test mod loads with `CLAUDE_CODE_ENABLE_FUNCTION_HOOKS` unset, `plugins/mods/` docs add no early-access or "without notice" warning, and #92533 stays closed); a docs page under `plugins/mods/` adds an early-access or "without notice" warning; #92533 is reopened. | 2026-12-01 |
| [Checkpointing: bash changes](https://code.claude.com/docs/en/checkpointing#bash-command-changes-not-tracked), [subagent edits](https://code.claude.com/docs/en/checkpointing#subagent-edits-not-restored) | Decline | Nothing to adopt, and the reason is the outcome: `/rewind` cannot be a mutating skill's undo story, because checkpoints do not cover bash-command changes or the edits of most subagents. The restored carve-out is narrow, covering only a `context: fork` skill running in the foreground, so a skill that mutates through a shell script or a background worker states a git-based rollback and never leans on `/rewind`. | The limitations section drops either the bash-command or the subagent exclusion. | 2026-08-10 |

## Component stances

> **Staleness disclaimer.** The platform changes constantly. Each row states our stance in our
> words; its component link is the pointer, and its as-of date is when the stance was last derived
> from that page. Always re-fetch the current page before acting on a row; never trust this table
> alone. A fetch that diverges from a row is that row's recheck trigger: re-derive the row and
> refresh its as-of date with the outcome.

| Component (pointer) | Stance | Rationale and constraints | As of |
|---|---|---|---|
| [Skills](https://code.claude.com/docs/en/skills) | Primary surface | The default unit of capability. Newer frontmatter is adopted case-by-case through the adoption gate: `paths`, `context: fork` (+ `agent`), `arguments`, skill-scoped `hooks` with `once`, and `model`, which we use only as a per-turn override, including for a forked subagent. Pointer for `model`: the [frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference). | 2026-09-29 |
| [`commands/`](https://code.claude.com/docs/en/plugins/components#commands) | Prohibited | Superseded by skills upstream; every new capability goes in `skills/`. Existing flat commands migrate to skill directories. | 2026-07-17 |
| [Agents](https://code.claude.com/docs/en/plugins/components#frontmatter-fields-in-plugin-agents) | Adopt on need | Plugin agents do not support `hooks`, `mcpServers`, or `permissionMode` (security restriction). Design within that limit rather than working around it. | 2026-07-17 |
| [Workflows](https://code.claude.com/docs/en/workflows#distribute-a-workflow-in-a-plugin) | Adopt on need | Native and not experimental: a script in `workflows/`, or wherever the `workflows` manifest field points (that field replaces the default scan), runs as a plugin-namespaced `/plugin:name` command. Availability, not maturity, is the constraint: plan gating and the user and organization off switches are upstream's, listed at [Turn workflows off](https://code.claude.com/docs/en/workflows#turn-workflows-off); so, as with `bin/`, never make a workflow the only path to a capability. Not "Wait": several plugins ship one (`plugins/*/workflows/`). For example, `/review:fanout run-everything` launches review's `fanout-sweep`, which keeps a main-thread fallback. Scripts follow the [workflow authoring convention](#workflow-authoring-convention). | 2026-10-02 |
| [Hooks](https://code.claude.com/docs/en/hooks) | Adopt on need | A plugin hook config carries no `${user_config.*}` token: an unset defaulted token drops the whole hook entry, so `scripts/check-hook-userconfig-argv.sh` rejects it. Read the `CLAUDE_PLUGIN_OPTION_<KEY>` mirror instead ([hook-config-delivery](../lib/references/hook-config-delivery.md)). On Windows, exec form launches an executable file (a `.exe`, for example) directly with the `args` array and no shell, so a shebang script or a `.cmd`/`.bat` shim is not a `command`, and neither is a bare `bash`, `sh`, `python`, or `python3` (a failed launch is non-blocking, so a guard then enforces nothing, unless its row sets `"onFailure": "block"`; see [hook budget](../lib/references/hook-budget.md#which-rows-set-onfailure-block)). Shell form with `"shell": "bash"` stays legal; every plugin hook row uses exec form, `"command": "node"` with the script path in `args`, except harness-ops' node-notice SessionStart row (shell form with no `shell` field, so it runs under bash, or under PowerShell on Windows without Git Bash; [prerequisites convention](../lib/references/prerequisites.md#hook-notices)) and the harness-ops hook-failure-audit Stop row (shell form with `"shell": "bash"`), because they must work when `node` is missing, and each `SessionStart` row that needs `node`, which runs `lib/node-or-skip.sh` in the node-notice row's shape so it exits 0 when `node` is missing ([prerequisites convention](../lib/references/prerequisites.md#hook-notices)), and the discovery and multi-agent docs-fetcher `Bash` gate rows (shell form with `"shell": "bash"`), whose front check starts `node` only for a payload that names a fetcher agent ([hook budget](../lib/references/hook-budget.md#which-rows-set-onfailure-block)). `node` must be on `PATH`, and we do not assume a Claude Code install brings it (pointers: [Exec form and shell form](https://code.claude.com/docs/en/hooks#exec-form-and-shell-form), [Install with npm](https://code.claude.com/docs/en/setup#install-with-npm)). We treat a hook that cannot start as a guard that enforced nothing, with the transcript notice as the only signal (pointer: [Other exit codes](https://code.claude.com/docs/en/hooks#other-exit-codes)). `scripts/check-hook-exec-form.sh` rejects a bare name other than `node`. `scripts/check-exec-form-windows-probe.sh` rejects a script path used as `command`; its non-Windows skip does not authorize converting `.sh` rows. The record is [Windows exec-form probe](#windows-exec-form-probe). Mods, the in-process hook form, are adopted in [ADR 0052](adr/0052-adopt-claude-code-mods.md) for Claude-Code-native UI and telemetry surfaces under capability governance, while guardrails stay out of mods and settings hooks stay where behavior must run with mods off. See the mods row under [Recorded gate runs](#recorded-gate-runs). Text a hook or mod sends Claude or the user follows [hook-observability](../lib/references/hook-observability.md#text-a-hook-adds-for-the-model-frequency-and-phrasing). | 2026-10-03 |
| [MCP servers](https://code.claude.com/docs/en/mcp) | Adopt on need | Clears the [plugin-acceptance security review](adr/0158-review-every-new-trust-surface-of-a-plugin.md) for egress and trust delegation. Also the only component type that can cost a consumer their prompt cache: every other kind only appends to the request, while enabling or disabling a plugin that provides an MCP server forces a full re-read whenever the server's tools load into the prefix instead of being deferred by tool search (pointer: [actions that invalidate the cache](https://code.claude.com/docs/en/prompt-caching#actions-that-invalidate-the-cache)). Because plugin MCP servers auto-connect (and stdio servers spawn) on every session where the plugin is enabled, no plugin ships an MCP server when it can degrade without one or use a CLI; any plugin that does ship a credentialed external MCP server sets `defaultEnabled: false` in its `marketplace.json` entry (the contract check refuses the key in `plugin.json`), passes `sensitive: true` secrets via `env` (stdio) or `headers` (HTTP/SSE/WS), wraps `npx` in `cmd /c` on Windows, and addresses sibling plugin MCP tools as `mcp__plugin_<plugin>_<server>__<tool>`. | 2026-08-10 |
| [LSP servers](https://code.claude.com/docs/en/plugins/components#lsp-servers) | Adopt on need | Consumer must have the language-server binary; declare the prerequisite per the failure-behavior rules. Set [`diagnostics: false`](https://code.claude.com/docs/en/plugins/manifest-reference) on each server: the default pushes errors to the agent after every edit, and checks here report in a git hook or CI. | 2026-12-24 |
| [Output styles](https://code.claude.com/docs/en/plugins/components#themes-and-output-styles) | Adopt on need | No additional constraints. | 2026-07-17 |
| [`bin/`](https://code.claude.com/docs/en/plugins/components#executables) | Decline | claude.ai organization plugin sync rejects a plugin with a top-level `bin/` (#5850), and `scripts/check-plugin-manifest-presence.sh` fails any plugin that adds one. Put executables under `scripts/` and invoke them via `${CLAUDE_PLUGIN_ROOT}/scripts/`. Bare-name invocation was never dependable either: `PATH` delivery is per-session and can silently fail ([anthropics/claude-code#68066](https://github.com/anthropics/claude-code/issues/68066)), and a `bash "…/x"` invocation does not match a `Bash(x:*)` allow rule. One exception: `external-agents` ships its public command in `bin/`, the gate exempts it by name, and organization sync skips that plugin ([ADR 0117](adr/0117-replace-the-official-codex-plugin-with-one-external-agents-plugin-and-a-skill-per-cli.md)). Another plugin that wants `bin/` needs its own record. | 2026-11-21 |
| Plugin `settings.json` ([changelog 2.1.323](https://code.claude.com/docs/en/changelog#2-1-323)) | `agent` prohibited by default | `agent` takes over the main thread, a consumer-hostile default for a marketplace plugin; any exception requires documented justification in the plugin README. | 2026-11-17 |
| [Monitors](https://code.claude.com/docs/en/plugins/components#monitors) | Wait | Experimental (`experimental.monitors`); interactive-CLI-only, unsandboxed at hook trust level, no `${user_config.*}` and no `CLAUDE_PLUGIN_OPTION_*` in monitor processes; keep running after mid-session disable. Re-verify before each audit. | 2026-07-17 |
| [Themes](https://code.claude.com/docs/en/plugins/components#themes-and-output-styles) | Wait | Experimental (`experimental.themes`); schema may change between releases. Re-verify before each audit. | 2026-07-17 |
| [Channels](https://code.claude.com/docs/en/plugins/components#channels) | Wait | No longer carries an official experimental label, but fails the adoption gate today: no fleet gap it fills. Re-verify before each audit. | 2026-07-17 |
| [Dependencies](https://code.claude.com/docs/en/plugins/dependencies) | Adopt on need (hard requires only) | Hard requires only. One plugin declares them, with no version constraint: `playgrounds` (a cross-marketplace dependency). | 2026-11-03 |
| Optional dependencies, manifest `optionalDependencies` ([changelog 2.1.331](https://code.claude.com/docs/en/changelog#2-1-331)) | Adopt on need | A listed plugin installs with its lister but can be disabled or uninstalled on its own, so it is optional collaboration: every reference to it keeps the "if enabled" guard and its fallback ([Design boundary](#design-boundary)). Listing a collaborator only saves the user an install step. No plugin lists one. | 2026-11-23 |

### Windows exec-form probe

`scripts/check-exec-form-windows-probe.sh` rejects an exec-form `command` that is not a real Windows executable ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). It does not rewrite rows. A `.sh` path, a `.cmd`/`.bat` shim, or bare `bash` as `command` stays illegal. `scripts/check-hook-exec-form.sh` keeps rejecting bare `bash` with the script in `args`. Every shipped hook row is exec form, except the shell-form rows listed under Scope in the [hook budget](../lib/references/hook-budget.md#exec-form-fleet-sweep): `"command": "node"` with `hooks/exec-bash.mjs` (canonical `lib/exec-bash.mjs`, bundled into each plugin through `scripts/plugin-bundles.txt`) and then the script. The launcher finds Git Bash and never `System32\bash.exe`. A default-off option is `--require-true NAME` (exit 0 unless `CLAUDE_PLUGIN_OPTION_NAME` is `true`). A default-on option is `--run-if-unset-or-true NAME` (exit 0 only when that variable is set to something other than `true`). Skill-frontmatter `args` is a YAML sequence, one element per argument.

- **Decision:** every exec-form `command` is a real Windows executable (`node`), never a shebang script, a `.cmd`/`.bat` shim, or bare `bash`, and no row relies on a shell or on the `shell` field while `args` is set. If a Windows spawn of that shape drops `args` or the process image is `bash.exe`, the fleet sweep stops.
- **Pointer:** for exec form on Windows, see <https://code.claude.com/docs/en/hooks#exec-form-and-shell-form> (read from the raw `.md`, 330,813 bytes, SHA-256 `57e3b47d55acfbae3dcdc112866c8c0f75528d8b5c4fca9bfcdaa904d4728218`); for the args drop, see [anthropics/claude-code#90495](https://github.com/anthropics/claude-code/issues/90495), open as of this date.
- **As of:** 2026-09-28.
- **Recheck trigger:** the hooks page changes what exec form requires of `command` on Windows, stops ignoring `shell` when `args` is set, or #90495 closes.

On a non-Windows host the spawn half prints a `SKIP` line and exits 0 when the row spellings are clean. That skip is fail-soft: it does not show that #90495 is absent, and it does not authorize converting `.sh` rows. On Windows the script spawns `node.exe` (a PE image, not a `.cmd`) with an args array and a stdin payload. A missing sentinel or a `bash.exe` image exits 1 with `ARGS-DROP` and the sweep stays stopped. `EXEC_FORM_WINDOWS_PROBE_LIVE=1` adds an opt-in `claude` hook run; without `claude` on `PATH` that half also skips fail-soft.

## Two-lane convention posture

A plugin must not arrive at an arbitrary consuming repo carrying pre-prescribed conventions. A
convention baked in as a fixed default, whether a branch-naming grammar, a commit structure, or a
directory layout, is a hardcoded assumption that the consumer's practice will never differ from the plugin's;
that is the definition of a dependency, and dependencies are externalized and abstracted, not shipped
as defaults. This governs every plugin and every convention, not one class. Two lanes hold:

1. **Non-conflicting good-practice defaults.** A shipped default is legitimate only when it is a
   good-practice value that cannot conflict in *any* repo the plugin drops into. This lane is narrow:
   most conventions a consumer already holds an opinion on (Conventional Commits in a repo that does
   not use them, for instance) do not qualify, because dropping the plugin in would then impose the
   wrong convention.
2. **Discover via setup, externalize as configuration.** In the general case the plugin's setup
   action or skill discovers the consuming repo's conventions, such as branch naming, commit
   structure, and patterns, and externalizes them as configuration extensibility points rather than coming to the
   table assuming them. A convention a consumer could reasonably do differently belongs in lane 2, as
   a discovered-and-externalized extensibility point, never as a lane-1 default.

**Consumer-tool port exception.** A consumer-tool port is a step where a skill runs, recommends or
builds on one of the consumer's languages, frameworks, tools, libraries or commands. It takes no
lane-1 default, however safe one looks: when the consumer's choice does not resolve, the skill
reports it unresolved and skips the step. The named exceptions are the ecosystem-resolution
contract's [kept classes](../lib/references/ecosystem-resolution-overview.md#what-may-name-an-ecosystem).

Lane 2's discovery for a consumer-tool port is the
[ecosystem-resolution contract](../lib/references/ecosystem-resolution-overview.md): read the record, then
what the repository states, then what its files imply, then ask when a person is present.

A bare lane-1 hardcode in a skill declared agnostic is a defect, mechanically caught rather than
asserted only in prose: a fixed default branch, forge, ecosystem, or tracker where the consuming
repo could reasonably differ. A detection-first or presence-gated use is compliant. A capability
genuinely and inherently locked to one branch, forge, ecosystem, or tracker declares that narrower,
inherent scope at the coupling site, the same declared-narrower-boundary allowance the
cross-platform contract makes for OS platform, rather than shipping the assumption bare under a
neutral name.

Two reviewer-visible comment tokens carry that declaration, and they differ in reach rather than in
strength. `portability-ok: <reason>` records one site: the coupling on that line (or the line below
a comment block carrying it) is excused and nothing else in the file is. `portability-scope:
<reason>` declares the whole file inherently locked, the case a forge-locked capability under a
forge-neutral name actually needs. Reach is the entire distinction, so the choice is a claim about
what is true: a per-site annotation on a file that is genuinely scope-locked leaves the file's real scope undeclared,
and a whole-file declaration used to silence one awkward line exempts every future coupling added to
that file, including ones nobody reviewed. Neither is a frontmatter field; both are ordinary
comments a reviewer reads in the diff. `scripts/check-skill-portability.sh` enforces this, with the
coupling tokens it matches held as data in `scripts/skill-portability-tokens.txt`.

Detection evidence is scoped to the coupling class that authored it. A command proving which
*branch* was resolved says nothing about which *remote* holds it, so it cannot excuse a hardcoded
remote name that happens to share the line. A guard that generalizes across classes turns one
legitimate resolution into a blanket exemption for couplings it never examined.

## Configuration ownership and scope

Choose one authoritative owner for each value:

| Concern | Owner and mechanism |
|---|---|
| Invocation-specific choice | Explicit skill argument |
| Personal or administrator-provided scalar | Manifest `userConfig` |
| Tracked repository convention or rich team policy (structured, policy-floor, per-operator-keyed, or state) | A documented file under the consumer project |
| Team-shared prose convention with no per-operator axis | A natural-language convention doc at the consumer's convention home, bound by the root instruction file's pointer line (config-cascade § Expression doctrine) |
| Personal project instruction | A documented, gitignored personal override where the convention supports one |
| Installed dependencies, cache, or generated machine state | `${CLAUDE_PLUGIN_DATA}`; exception: the upstream docs cache several plugins share lives in a user-scope directory, because plugin data is separate for each plugin and deleted on uninstall, so it cannot be shared. Move the cache if Claude Code ships a shared plugin data directory |
| Bundled plugin code and assets | `${CLAUDE_PLUGIN_ROOT}` |

`userConfig` is not repository configuration: a value a team shares through the repository belongs
in a tracked file (the table above), never in `userConfig`. The configuration prompt and storage are
Claude Code's; plugin skills never hand-edit `pluginConfigs` or invent a marketplace-qualified
plugin ID.

- **Pointer**: when deciding which settings scopes a stored option is read from, fetch
  [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) and
  [`--settings`](https://code.claude.com/docs/en/settings#change-a-setting-for-one-session) live.

Every secret option is `sensitive: true` (the `sensitive` bullet below covers platforms without a
supported keychain). Before a component field references `${user_config.KEY}`, confirm that the
field substitutes it and that the option is not sensitive where the field excludes sensitive
values. A hook that needs the value reads the hook-only `CLAUDE_PLUGIN_OPTION_<KEY>` mirror instead
(below); no other field has an environment fallback. Our plugin hooks use no `${user_config.*}` token in any form (the Hooks row under
[Component stances](#component-stances)).

- **Pointer**: when choosing where an option's value is stored or which field may reference it,
  fetch
  [Where values are stored](https://code.claude.com/docs/en/plugins/manifest-reference#where-values-are-stored),
  [Reference a saved value](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value),
  and
  [Fields that run through a shell](https://code.claude.com/docs/en/plugins/manifest-reference#fields-that-run-through-a-shell)
  live.

Use `userConfig` to its full native extent. Every personal or administrator scalar that flows
through a custom channel, whether an environment-variable toggle, a gitignored personal file, or a
documented hand-edit, migrates to `userConfig` with the schema used honestly:

- correct `type` (`string`, `number`, `boolean`, `directory`, `file`);
- a `default` that preserves zero-config behavior;
- `required: true` only where the plugin is genuinely unusable without the value;
- `sensitive: true` for secrets, noting that on platforms without a supported keychain the value
  lands in `~/.claude/.credentials.json`, so verify storage on the target platform before migrating
  a secret; and
- `claude plugin install --config` documented in the plugin's setup skill for headless use,
  following the short form in the
  [plugin-reconfiguration convention](../lib/references/plugin-reconfiguration.md), which owns
  the rerun behavior, its caveats, and the verified-version record; and
- for any `sensitive: true` option, the plugin's README documents `/plugin configure
  <plugin>@<marketplace>` as the rotation/clear path (plugin identity is always
  marketplace-qualified; the bare name alone is not a documented command under a same-name,
  two-marketplace install). This is the only way to change or blank a sensitive
  value after initial enable. The `/mcp` server menu's "Clear authentication" is OAuth-only and
  silently no-ops for a plugin using static `userConfig`-substituted headers, and `/plugin`'s own
  detail view carries no reconfigure entry once a required value is already set. Targetless prose
  ("use `/plugin configure`") names the surface, not an install identity, and stays unqualified.
  Keep this guidance whether or not the official docs site documents `/plugin configure`; to check
  what upstream covers, fetch
  [plugin CLI reference § plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
  live.

Hook processes read the native `CLAUDE_PLUGIN_OPTION_<KEY>` mirror, a hook-only export: a Bash
call made by a skill and monitor processes do not receive it. A non-hook consumer (a script,
a skill-invoked shell script) takes the value through non-sensitive `${user_config.*}` substitution
in skill or agent content, an explicit argument, or a component field that substitutes it. The
custom environment variable is retired when the migration lands.

Every hook except the gates that confine a subagent must have its own `<name>_enabled` boolean
setting, never a custom env channel (enforced by `scripts/list-hook-enablement-gaps.sh` and
`scripts/plugin-contracts/hook-enablement-and-keying.mjs`). `lib/hook-enabled.{sh,mjs}` and
`lib/mod-hook-enabled.ts` implement the precedence (user layer over repository layer over plugin
default; for a security guard, a repository `false` is ignored). `enabledPlugins` turns the whole
plugin on or off.

A mod follows the same ownership. Its `register` receives the plugin's `userConfig` values as
`options`, read from `pluginConfigs` in user settings or in managed settings for an organization.
A project turns the plugin, and with it the mod, on or off through `enabledPlugins`.
Structured machine tuning lives in a documented machine file, as context-usage's `zones.json` does.
A mod is extended through those surfaces, never a private signal between scripts, and ships no
compatibility shim for builds below its declared version floor (pointers:
[reference: files](https://code.claude.com/docs/en/plugins/mods/reference#files),
[reference: settings and environment variables](https://code.claude.com/docs/en/plugins/mods/reference#settings-and-environment-variables)).

`plugin.json` owns `version`. `scripts/generate-marketplace.mjs` projects a copy into the marketplace
entry; never edit that copy by hand.

For project configuration, use neutral repository-relative paths anchored at
`${CLAUDE_PROJECT_DIR}`. Validate configured paths at the boundary, reject absolute paths and traversal
when the contract requires containment, and document precedence. Do not add an environment variable
merely to create a second configuration channel.

Apply the same anchoring rule to bundled assets: one skill citing another skill's supporting file
writes the full `${CLAUDE_PLUGIN_ROOT}/skills/<other-skill>/<path>` form, optionally paired with a
relative markdown link target for browsing on GitHub, for example
``[`${CLAUDE_PLUGIN_ROOT}/skills/audit/context/suppression.md`](../audit/context/suppression.md)``.
A bare `context/…`-style path is reserved for a skill's own supporting files; it resolves against
the citing skill's directory, so a cross-skill citation written that way points at a file that is
not there.

This permission stops at the plugin boundary. It exists because a plugin is the unit that ships:
one `plugin.json`, one version, one marketplace entry, and skills that always travel together, so
a citation between two skills in the same plugin cannot arrive at an absent file.
**Do not cite a skill in another plugin in this marketplace by a path or a URL into its `skills/`
folder.** Plugins install independently, so that path can genuinely be missing at runtime; cite the other
plugin's skill by its `/plugin:skill` invocation instead, or promote the shared content to a
convention doc both plugins can cite. A third-party skill's URL, such as a route row's external
`pointer`, is a citation for a reader and stays allowed. The same limit applies to
anything outside `plugins/`: `docs/**` and `.claude/rules/**` cite skills by slash invocation, never
by path. A record under `docs/upstream/` is exempt: it may cite our plugin files as evidence for its
rows, because no agent loads it at runtime, by a permalink pinned to a commit (`blob/<sha>/<path>#L<n>`,
with `?plain=1` before the `#L` for a Markdown file), never a bare path and line. The pin records the tree
as of its audit, and a re-audit moves it. The line-citation ratchet in `scripts/check-line-citations.py` covers these
records, so a bare line number added to one fails.

Heading anchors are never a citation target, in either direction. A heading is body structure, and
renaming one is exactly the refactor a skill must stay free to make.

The full public-surface contract this narrows is
`/docs-hygiene:audit-encapsulation`'s, which audits against it.

## One owner per value

Inside a plugin, code reads each value (a threshold, a default, a path, a frame rate, a package pin)
from one owner. [Configuration ownership](#configuration-ownership-and-scope) settles which surface
a consumer sets a value through; this rule settles where the plugin's own values live.

- Code reads the owner and never repeats the literal.
- Docs cite the owner and do not restate the number. A copy generated from the owner is not a second
  owner.
- Measurement records keep their numbers: a recorded result is data about one run, not a restatement.
- A skill body never restates a volatile external specific. It states our decision and carries a
  section-anchored pointer; only a number or string may be stored, per
  [standards, "Upstream bodies are read-on-demand"](https://github.com/melodic-software/standards/blob/main/standards/engineering/documentation-and-citations.md#upstream-bodies-are-read-on-demand).
- A value read from two languages lives in a JSON file both read.

Worked example: `animation`'s brush defaults live in `skills/rotoscope/scripts/brush.json`, read by
both `roto.js` and `measure.py`.

## Setup is explicit and repeatable

A plugin requires a `setup` skill iff it has (a) a consumer-project configuration surface, (b) an
external prerequisite such as a CLI, service, or credential, or (c) non-trivial `userConfig`. Apply the
criteria through the modular, configurable, repo-, machine-, and user-agnostic lens; zero-config
zero-prerequisite plugins are exempt, because a setup skill there would have nothing to verify and nothing to advise. For formatter and linter
plugins the requirement is a thin check-centric setup; where one is not yet shipped, the fleet
conformance audit tracks the gap.

`userConfig` is **non-trivial** when at least one option has a correct value that Claude Code's
native configuration prompt alone cannot establish. An option is non-trivial when it

- names an external referent whose existence, writability, validity, or identity must be verified
  before the plugin behaves as advertised: a path, file, credential, token, account, or model
  identifier;
- carries no default preserving documented zero-config behavior, so the plugin is degraded or blocked
  until the consumer supplies a value; or
- is coupled, meaning its correct value depends on another option's value, or on state outside the
  manifest (wiring, a tracked file, a repository convention), so the set cannot be settled option by option.

Every other option is trivial: a self-contained scalar, boolean, number, or closed enum, with a
default preserving zero-config behavior and no illegal value to get wrong, including one whose
out-of-set values are documented as falling back to that default. A manifest is trivial when all its
options are, however many it holds: count is not the test and neither is declared `type`.

The line follows from the native prompt being a collector, not a verifier. It stores what the
consumer typed; it never confirms the path exists, the token authenticates, or two options agree. A
`setup` skill's `check` is the only surface that can, which is why a non-trivial option requires one.
A trivial option requires none: every legal value is valid by construction and the default already
works, so a `setup` skill would have nothing to verify and nothing to advise. Criterion (c) is the
only criterion this definition governs. A plugin whose `userConfig` is trivial still requires setup
whenever (a) or (b) holds, which is the ordinary case for a plugin whose real surface is a project
config file or an external tool and whose manifest carries only a kill switch.

**Stated as fleet coverage:** a plugin declaring `userConfig` ships a `setup` skill **unless every
declared option is trivial** by the test above *and* neither (a) nor (b) holds. Declaring
`userConfig` at all is not the trigger, and neither is the option count. The blunter rule
"declares `userConfig` ⇒ ships a setup skill" reads as a coverage gap wherever a plugin's whole
manifest is one kill switch, and closing that "gap" adds a setup skill with nothing to verify, which this section forbids. Applied
to a real case (#3111): `context-budget` and `repo-hygiene` each earn one on (b), for a `node`
engine and a `git`-dependent tier set whose absence the native prompt cannot see.

The uniform contract: the skill is named `setup`, sets `disable-model-invocation: true`, because
setup has side effects a person should trigger by hand (Pointer:
<https://code.claude.com/docs/en/best-practices#put-team-procedures-in-skills>), and offers `check` (read-only inspect and verify) and `apply` (idempotent configure) actions. This
contract is exception class (ii) of the fleet's invocation-mode rubric
([`lib/references/invocation-mode.md`](../lib/references/invocation-mode.md)), which owns the
default and the other reasons a skill may set the flag. The
rest of the shape is house doctrine, and says so: upstream documents native *initialization*
surfaces (below) but takes no position on a consumer-facing `setup` skill, so the `check`/`apply`
split and the criteria above rest on the reasoning given here rather than on upstream backing. This
is a normative target: setup skills that predate this contract are nonconforming until brought into
conformance, and the fleet conformance audit tracks the gap rather than treating it as
closed. Setup must be:

- idempotent and safe to rerun;
- transparent about what it inferred, changed, skipped, or could not verify;
- limited to configuration the plugin owns;
- safe for existing files, preserving unrelated user content;
- runtime-grounded: `check` probes the artifact it is checking, never the setup skill's own account
  of it;
- evidence-bearing: after making or routing a change, it reports the stored value it *observed*,
  and says plainly where it could not observe one, never an unobserved change;
- non-interactive when complete arguments are supplied, so automation and headless use remain possible; and
- limited to one evidence-gated line per plugin for a model-invocable skill inside the single shared `<!-- BEGIN GENERATED: plugin-conventions -->` block in root `AGENTS.md`, written only after confirmation (or `--yes`) while leaving other plugins' lines and surrounding prose untouched and refusing unbalanced markers, duplicate plugin lines, draft markers, or symlinked `AGENTS.md`.

The runtime artifact is the single source of truth for what it requires and how it resolves things:
the hook script and the libraries it sources, the bundled scripts, or the skill and reference files
the plugin ships. A `setup` skill's prose is a second copy of that account and goes stale without
saying so, which is why `check` probes what the artifact actually does and reports a PASS/FAIL/INFO
table with one remediation line per FAIL, modifying nothing. For a row the probes do not settle, it
reads every file the artifact names, since an entry script hides what it sources, or runs the
shipped command that reports from them (guardrails' `lib/list-options.mjs`).

The readback is a property of the `setup` skill, not of the `apply` verb: it belongs to whichever
action made or routed the change, so a check-only skill (below) carries it in `check`. Where the
change was routed to a surface setup may not write, such as Claude Code's native configuration flow
or an edit left to the operator, the rule is unchanged.

**Keep two claims apart:** that the write was issued and stored, and how the *running* session
behaves. They can legitimately disagree, so a naive readback reports false failures, and reporting
one as a failed write is the specific error this clause exists to prevent. Verify the effective value
by re-checking in a **fresh session**, and never claim an unobserved change. A same-session `check`
therefore satisfies the bullet above by reporting the stored value it observed *and* naming the
running session's behavior as not yet established, not by pretending that session already reflects
the write. The stored value read in-session is current; it is the behavior that lags.

Two mechanisms are offered across the fleet as the reason the two diverge: that a `${user_config.*}`
value is substituted into skill content at load, and that a hook's `CLAUDE_PLUGIN_OPTION_*` mirror
comes from an environment fixed at session start. Neither is verified here, and a fresh-session
re-check is right either way. Never store setup state in `${CLAUDE_PLUGIN_ROOT}`: updates replace it.

Setup is one **plugin-level** `setup` skill, never a per-skill setup action. Setup granularity
follows install granularity: a plugin installs and is configured as a unit, and its configuration
surface, covering tracked project files, external prerequisites, and `userConfig`, is plugin-scoped and
routinely shared across skills, so one `setup` skill is the single discoverable entry point
(`/<plugin>:setup`) and the one place `disable-model-invocation` is set for configuration, not a
flag fragmented across per-skill actions. Where distinct skills carry distinct readiness, the one
setup skill aggregates and reports it per skill.

`disable-model-invocation` is a whole-skill flag, so `setup` cannot hide `apply` from Claude and
leave `check` reachable. A hook or probe that points at a read-only check therefore names the plugin's
bundled checker, `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, which Claude can run and which
installs and writes nothing, or a read-only script in the plugin's `scripts/` for a probe the checker
cannot express, never `/<plugin>:setup check`, which the flag hides from Claude. `setup` keeps
`true`, and `apply` stays manual. Decision record: we set the flag per skill, because we found no
per-action invocation flag.
Pointer: for `disable-model-invocation`, see
<https://code.claude.com/docs/en/skills#frontmatter-reference> and
<https://code.claude.com/docs/en/skills#control-who-invokes-a-skill>. Recheck trigger: a Claude
Code release adds a per-action invocation flag, or that field stops applying to
the whole skill.

The verb set is deliberately closed at `check` and `apply`: no standalone `remove`, `reset`, or
`migrate` verb joins the mandatory contract (teardown, where genuinely needed, rides as a `remove`
argument to `apply`, per the teardown rule below). `apply` is *state-assessing*: it reads current
state and converges, which the idempotency and preserve-unrelated-content requirements above already
demand, named as a verb contract rather than a new bar. It reconciles conservatively: write only
the keys the run settled (an absent key keeps resolving to its current default), preserve keys it
does not recognize, and report (never silently rewrite) values it cannot reconcile, so an obsolete
or renamed key surfaces on re-run instead of sitting silently inert. Schema evolution is handled this way, without a separate `migrate` verb: a plugin
that versions its own config contract may carry a forward, directional, user-confirmed upgrade of a
recognized older version, still under `apply`, never a separate verb and never a silent write (the
versioned standards index is the fleet example), while a plugin that instead takes a
clean-break path relocates by hand with no compatibility tooling. What the clean-break stance rules
out for either is *silent* backward-compatibility shims and dual-read windows that translate a
changed shape behind the user's back. The one sanctioned dual-read is the declared, WARN-visible
deprecation window config-cascade § Expression doctrine defines for a surface re-expressed as a
convention doc: the retired file is read as authority while present, every run says so, and the
window is bounded by that surface's retirement record. `reset` decomposes to teardown plus `apply`.

**Retirement declaration is mandatory.** A plugin that retires a consumer-facing convention, whether
a file it no longer reads, a gitignore line it no longer recommends, or a directory it renamed, appends
a record to its `retirements.yaml` in the same PR, so setup `check` detects the leftover in every
consumer repo and `apply` offers the gated cleanup (owner:
`lib/references/retired-conventions.md`).
Bespoke detection prose in a setup skill is the drift this replaces; a retirement without a record
is a defect.

Setup may inspect the repository and create or update the plugin's tracked project configuration. It
must not write into the installed plugin cache, mutate Claude Code user settings, or write
`pluginConfigs`. Personal scalar configuration is collected through Claude Code's native plugin
configuration.

`apply` is owed wherever the plugin owns a **writable artifact**, and only there. The test is
ownership plus permission, not location: an artifact whose schema this plugin defines and documents
*and* which this contract permits setup to write, either its tracked project config or a machine-scope
file the plugin owns and the operator may edit, is reachable through `apply`, scoped to exactly that
artifact and nothing adjacent to it.

**Check-only carve-out.** Where a plugin's configuration contains no writable artifact, a
check-only setup is conforming: `check` verifies and reports, and no `apply` is offered because there
is nothing it could conformingly write. Three kinds of surface qualify, in any combination:

- **Native `userConfig`.** Reconfiguration routes through the native flow (`/plugin configure
  <plugin>@<marketplace>`, see above); the only thing an `apply` could write is the `pluginConfigs`
  this contract forbids.
- **Claude Code settings this contract forbids setup to mutate**: statusline wiring, a settings-level
  key, anything in the user's own `settings.json`. This configuration is neither `userConfig` nor tracked
  project config; the prohibition two paragraphs above is what makes it unwritable, and a plugin
  whose behavior is delivered through it is a normal shape, not an exception. Silence is not the
  conforming response: `check` prints the exact edit, fully resolved and ready to paste, states that
  it is the operator's to apply, and names what re-invalidates it (a plugin update moving
  `${CLAUDE_PLUGIN_ROOT}`, say).
- **External prerequisites setup can only verify**: a system tool, service, or credential, per the
  prerequisites section. `check` probes and reports the remediation; installing is the operator's
  decision, and the agent runs the fix only on the operator's yes
  ([When a check fails](../lib/references/prerequisites.md#when-a-check-fails-offer-the-fix-run-it-on-a-yes)).

Check-only follows only from having nothing conforming to write. A plugin with even one writable owned artifact takes the narrow-write shape
instead, with `apply` bounded to that artifact, while every unwritable surface is still handled the
check-only way above. Which shape a plugin takes is settled by its surface, not by its author, and
both are conforming when the surface is what selected them. Two plugins with the same unwritable
settings can therefore differ legitimately: the one that also owns a documented machine-scope
file must offer the narrow `apply`; the one that owns nothing writable must not invent one. A
no-op `apply`, one that runs `check` and routes guidance but writes nothing, is that invented
verb and is non-conforming: the guidance belongs in `check`'s output.

One exception: a plugin whose only writable artifact is an optional policy file with no sensible
default content stays check-only, because its `apply` would be that no-op. `disk-hygiene` is the only
one, and `scripts/validate-plugin-contracts.mjs` lists it by name.

Bare `apply` converges to the configured state and never removes. Genuine teardown, converging to
the *absence* of the plugin's own tracked project config, is the one thing `apply` will not do
unasked. A plugin that genuinely needs it exposes it as an optional apply-scoped operation (an
`apply remove`, under the same never-blind, preserve-unrelated discipline), bounded to the tracked
project config the plugin owns and never to `pluginConfigs`, whose reconfigure-or-clear path stays
the `/plugin configure` flow the check-only carve-out above routes to. Teardown stays off the
mandatory contract because it is destructive and, across the fleet today, unexercised. That is grounds to
defer it with a trigger, not proof it is never needed: a second plugin needing teardown graduates a
shared teardown shape into an owner doc before that second adopter, a step the fleet conformance
audit checks, the same enforcement every convention-registry row rides. The distinction is config versus
data: removing the plugin's own tracked setup config is teardown, whereas an apply-scoped operation
that mutates a managed inventory the plugin maintains (a status change over existing entries, say)
is ordinary `apply` surface, not teardown, and does not trip that trigger.

Two native idioms are the sanctioned initialization surfaces: the `Setup` hook event for headless
and CI preparation, and a `SessionStart` hook comparing a bundled manifest against its
`${CLAUDE_PLUGIN_DATA}` copy for runtime-dependency installation. Pointer: for the `Setup` event and
the flags that fire it, see <https://code.claude.com/docs/en/hooks#setup>; for the data-directory
install idiom, see
<https://code.claude.com/docs/en/plugins/components#install-dependencies-into-the-data-directory>.

These native idioms complement the `setup` skill; they do not compete with it, and native-first is
honored either way. The skill is the interactive, discoverable consumer-configuration face
(check/apply over tracked project config), a need no native hook exposes, so the skill is not a
redundant custom mechanism. The `Setup` hook event and `SessionStart` install hook are the
unattended faces the same plugin may also carry, and unattended init routes to them rather than a
custom channel. Where both exist they converge to one idempotent state. The `setup` skill fulfills
the `setup`-skill requirement above; these native idioms may complement the headless dimension, and
never replace it.

### Install subactions and refusal

The `apply` verb stays closed. A write that installs something is an optional subaction of `apply`,
never a new verb and never implied by bare `apply`. Subaction **names** stay locally informative;
the fleet does not converge onto one spelling (#3574).

Four sanctioned shapes, picked by what the write installs and where it lands. The name follows the
write and stays locally informative; the shape does not follow the name.

| Shape | When |
|---|---|
| Consumer-repo dependency | the write adds one named tool to the consumer's own repo through the repo's package manager, so the manifest or lockfile records it |
| Machine-global CLI | the write installs the one CLI the plugin exists to drive, into the machine's global package prefix |
| Plugin-owned dependencies | the write provisions the plugin's own runtime: node dependencies under `${CLAUDE_PLUGIN_DATA}` plus a Playwright Chromium build, and touches nothing in the consumer's repo or the global npm prefix; where the browser and any OS packages land is stated per subaction |
| Hook file | the write copies the plugin's git-hook entry scripts into the clone's hooks directory (local) or a committed `.githooks/<plugin>/` (shared), through the check-placement convention's installer |

A new install subaction fits one of those four by what it writes. It does not invent a fifth, and it
does not rename a sibling to match. Names are not one grammar: `install-cli` and `install-lint` each
install one named tool, while `install-deps` and `install-build-deps` name a class.

A write that installs nothing, such as a config file or a settings rule, is not an install
subaction and carries no `install-` prefix: guardrails `identity-domains` and `read-deny`.

**Refusal template.** A setup whose hook only calls a tool on the consumer's files, and which has no
install path recorded in the consumer's repo, declines to install. It uses this shape, not a
plugin-specific rationale: print the consumer-run command; do not invent `apply install-<tool>` to
work around the gap; name every reason that applies; at least one always does.

1. The hook resolves the tool on `PATH`, so the install it can use is machine-level (a global bin
   directory such as `$GOPATH/bin`, cargo, Homebrew, a pre-built binary); a dependency recorded
   through the repo's package manager, such as a `go.mod` tool line, is not one the hook finds.
2. The tool publishes several official install methods, so choosing one is the consumer's call.

The discriminator is the preamble, not the install command. A plugin that exists to drive a CLI
(context7's `ctx7`, playwright's `@playwright/cli`) installs it machine-globally under the
Machine-global CLI shape. A plugin whose hook only runs a tool over the consumer's files
(go-format's `goimports`, spelling's `typos`) refuses under the list above, though that tool is
also its subject. A machine-global or `@latest` install is not itself a reason to refuse.

`go-format` (no `install-goimports`: the hook resolves `PATH` only, reason 1) and `spelling` (no
`install-typos`: cargo, Homebrew, Conda, pacman or a pre-built binary, reasons 1 and 2) are the
current refusals. They stay; they are not defects against a missing subaction.

- **Decision:** install subactions fall into four shapes by what they install (consumer-repo
  dependency, machine-global CLI, plugin-owned dependencies, hook file); names are not converged;
  a refusal names the reasons that apply from the list and never excludes a sanctioned subaction.
- **Pointer:** #3574. What each live subaction installs, and where, is stated in the setup skill
  that declares it: each `/<plugin>:setup` skill naming an `install-*` subaction. The
  refusals: `/go-format:setup` and `/spelling:setup`. Tokens such as `install-hint` and
  `install-browser` are not setup subactions.
- **Recheck trigger:** a setup skill adds an install subaction that fits none of the four shapes, a live
  subaction changes what or where it installs, or a maintainer converges the fleet onto one
  spelling.

## Prerequisites and failure behavior

Declare every required runtime, shell, CLI, service, credential, and platform constraint at the point
of use and in the plugin README. Never download or execute an undeclared tool as an incidental fallback.
The [prerequisites convention](../lib/references/prerequisites.md) owns the machine-readable
declaration and its checker, and the rule for running a declared fix: the agent offers it and runs
it only on the user's yes ([When a check fails](../lib/references/prerequisites.md#when-a-check-fails-offer-the-fix-run-it-on-a-yes)).

Classify absence deliberately:

- **Required for correctness:** stop at the entry point with a concise remediation message.
- **Required for an optional feature:** warn visibly, skip only that feature, and continue with the
  documented reduced result.
- **Not applicable:** exit quietly and successfully.

Count as a dependency anything the plugin assumes about the machine: an external binary and the
version it needs, a network port, a fixed size or resolution, another plugin's file layout, an
installed browser, and a lookup on `PATH`. Each gets one verdict: behind a port
([Skills are processes](#skills-are-processes)), a `userConfig` value, presence-gated with the
absence class above, documented as a prerequisite, or fixed.

Anything with a runtime prerequisite (for example `jq` on `PATH`) degrades gracefully, never a hard
crash. Absence is surfaced to both the agent and the user; a candidate channel for durable
visibility is the hook-telemetry convention's OTel surface. A silently skipped
feature is a defect. The broader false-green class, healthy-while-dead and green-with-hidden-
findings on health, status, advisory, and gate surfaces, is owned by the
[liveness-assertion convention](../lib/references/liveness-assertion.md); this section's
prerequisite-absence rules are one slice of that contract, specialized here for runtime absence.

Hooks follow the event's official control contract. Use a blocking result only when the event can still
be blocked and the hook is enforcing a policy. Advisory hooks surface a visible non-blocking diagnostic.
Surface every error, and report the result the run actually produced.

## Convention registry

One owner doc per shared concern. This registry names and points, never restates; each owner doc
carries the rules, versioning, and adoption story. A new cross-plugin convention lands in an owner
doc before a second plugin adopts it. Fleet audits check conformance per row.

| Shared concern | Owner |
|---|---|
| Lifecycle artifact protocol | [`docs/plugin-artifact-protocol.md`](plugin-artifact-protocol.md) |
| Shared hook utility modules | `lib/hook-*.sh`, delivered to plugins through `scripts/shared-copies.txt` or `scripts/plugin-bundles.txt` |
| Cross-plugin shared-source clusters | `scripts/cross-plugin-source-registry.txt` |
| Config cascade: consumer-config layering, precedence, personal override naming, and expression form | [`lib/references/config-cascade.md`](../lib/references/config-cascade.md) |
| Worktree placement root (`worktreeroot.path` git config vendor section) | [`plugins/source-control/reference/worktree-root-convention.md`](../plugins/source-control/reference/worktree-root-convention.md) |
| Plugin reconfiguration: native `/plugin configure` and headless `--config` routes, plus the verified-version record | [`lib/references/plugin-reconfiguration.md`](../lib/references/plugin-reconfiguration.md) |
| Commit-convention enforcement boundary | `lib/resolve-convention-pattern.sh` (POSIX ERE enforcement resolver) |
| PR-body required-sections convention | `plugins/source-control/reference/config-resolution.md` and `plugins/source-control/skills/pull-request/scripts/check-body-sections.sh` |
| Ecosystem command resolution | [`lib/references/ecosystem-commands.md`](../lib/references/ecosystem-commands.md) |
| Ecosystem resolution: how a skill finds the consumer's language, framework, tool and library choices, run kinds, the record table and carriers | [`lib/references/ecosystem-resolution-overview.md`](../lib/references/ecosystem-resolution-overview.md); carrier plugins hold generated copies of its generic text |
| Hook telemetry | [`lib/references/hook-telemetry.md`](../lib/references/hook-telemetry.md) |
| Hook observability (status/failure surfaces) | [`lib/references/hook-observability.md`](../lib/references/hook-observability.md) |
| Hook precision (false-positive discipline) | [`lib/references/hook-precision.md`](../lib/references/hook-precision.md) |
| Hook config delivery (userConfig→hook channel matrix) | [`lib/references/hook-config-delivery.md`](../lib/references/hook-config-delivery.md) |
| Hook enablement: an on/off setting for every hook | `lib/hook-enabled.{sh,mjs}`, `lib/mod-hook-enabled.ts`, `scripts/list-hook-enablement-gaps.sh`, and `scripts/plugin-contracts/hook-enablement-and-keying.mjs` |
| Permission-rule hygiene | [`lib/references/permission-rule-hygiene.md`](../lib/references/permission-rule-hygiene.md) |
| Plugin-data report keying, retention, and overwrite | `lib/state-key.sh` and `scripts/plugin-contracts/hook-enablement-and-keying.mjs` |
| On-demand dependencies (pinned lockfile, `npm ci` into the plugin data directory, no vendored bundles) | [`lib/references/on-demand-dependencies.md`](../lib/references/on-demand-dependencies.md) |
| Prerequisites: the `prerequisites.json` schema, the `lib/prerequisites.mjs` checker, and the undeclared-tool gate | [`lib/references/prerequisites.md`](../lib/references/prerequisites.md) |
| Repository standards index | [`lib/references/standards.md`](../lib/references/standards.md) |
| Enforcement ladder: the rung order, each reader's selection rule, and where boundary rules live | [`lib/references/enforcement-ladder.md`](../lib/references/enforcement-ladder.md), with generated plugin copies |
| PR scope budget for agent-authored improvement PRs | [`lib/references/pr-scope-budget.md`](../lib/references/pr-scope-budget.md) |
| Target scope: one target by default, several repositories on request, per-repository writes | [`lib/references/target-scope.md`](../lib/references/target-scope.md), with generated plugin copies |
| Type discipline: the type rules design, implementation and review apply | [`lib/references/type-discipline.md`](../lib/references/type-discipline.md), with generated plugin copies |
| Skill layout contract and evals schema | `skill-quality` plugin (contract gate + bundled schema) |
| Review severity vocabulary | `review` plugin (`context/severity.md`) |
| Dynamic-context (`!`) precompute: when to inject, fallback binding, `shell:` declaration | `/playbooks:skill-authoring`, which owns and states the precompute contract |
| Skill invocation-mode rubric | [`lib/references/invocation-mode.md`](../lib/references/invocation-mode.md) |
| Skill invocation-context rubric (`context: fork`, background posture) | [`lib/references/invocation-context.md`](../lib/references/invocation-context.md) |
| Skill argument shape and `argument-hint` string style | `scripts/plugin-contracts/argument-hint.mjs` and `/playbooks:skill-authoring` |
| Plugin names and `userConfig` option text (titles, descriptions, types) | `scripts/plugin-contracts/option-naming.mjs` and [`schemas/plugin-option-naming/shared-options.json`](../schemas/plugin-option-naming/shared-options.json) |
| Seam phrasing (presence-gated fallbacks), and references to Claude Code's own surfaces | [`lib/references/seam-phrasing.md`](../lib/references/seam-phrasing.md) |
| Routing as data: route rows, detection by name, team routing layer, degradation | [`lib/references/routing-as-data.md`](../lib/references/routing-as-data.md) |
| Loop-lane topology, escalation, capability tiers, loop invariants | [`lib/references/loop-lane/README.md`](../lib/references/loop-lane/README.md) |
| PR pipeline: stages, CI lane boundaries, activity contract, merge rungs, config schema | [`lib/references/pr-pipeline.md`](../lib/references/pr-pipeline.md) |
| Execution target: which host runs each local-lane stage, the cloud launch rule, the stage-start probe and fallback | [`lib/references/execution-target.md`](../lib/references/execution-target.md) |
| Workspace environment: the `setup`, `up`, `info` and `down` commands a consumer declares per worktree, read from the default branch | [`lib/references/workspace-environment.md`](../lib/references/workspace-environment.md) |
| Finding suppression (deliberately-kept audit findings) | [`lib/references/finding-suppression.md`](../lib/references/finding-suppression.md) |
| Liveness assertion (false-green / healthy-while-dead surfaces) | [`lib/references/liveness-assertion.md`](../lib/references/liveness-assertion.md) |
| Detector findings (non-fanout producers reaching the apply relay) | [`lib/references/detector-findings.md`](../lib/references/detector-findings.md) |
| Candidate handoff: read-only `--repo`/`--json`/`--unattended` flags, the `candidate-handoff/v1` stdout envelope, Stage 1 purity, adoption by direct emission or lossless mapping | [`lib/references/candidate-handoff.md`](../lib/references/candidate-handoff.md) |
| Fresh-eyes declaration pattern contract | `/skill-quality:check`, which owns and enforces the declaration spec |
| How to read an upstream page, and what an absence claim needs | [`docs/official-docs.md`](official-docs.md#reading-a-page) |
| Windows path emission across the Git Bash → native boundary | [`lib/references/windows-path-emit.md`](../lib/references/windows-path-emit.md) |
| Pre-PR step order (where outcome verification sits) | [`lib/references/pre-pr-ordering.md`](../lib/references/pre-pr-ordering.md) |
| Mod authoring: pointers at the upstream mods pages, mod versus settings hook, packaging, version floor, the CI capability gate, facts upstream does not state | [`lib/references/mod-authoring.md`](../lib/references/mod-authoring.md) |
| Always-on hook cost ceiling | [`lib/references/hook-budget.md`](../lib/references/hook-budget.md) |
| Untrusted-content framing contract | [`lib/references/untrusted-content.md`](../lib/references/untrusted-content.md) |
| Running reviewed code: the two consent forms, the unattended test, the downstream-probe exclusion, evidence labels and the refute-gate prompt | [`lib/references/run-reviewed-code.md`](../lib/references/run-reviewed-code.md), with generated copies in the bugs and review plugins |
| Record bundle: a markdown record with its diagrams and media, views kept outside | [`lib/references/record-bundle.md`](../lib/references/record-bundle.md) |
| Reply affordance on decision-collecting artifacts | [`lib/references/rendered-views.md`](../lib/references/rendered-views.md#reply-affordance-rule) |
| Export button on interactive HTML artifacts | [`lib/references/rendered-views.md`](../lib/references/rendered-views.md#export-button-rule) |
| Retired-convention detection and cleanup (manifest + shared helper) | [`lib/references/retired-conventions.md`](../lib/references/retired-conventions.md) |
| Recommendation basis: grounding bar, `Basis:` label, and old → new → why re-statement | [`lib/references/recommendation-basis.md`](../lib/references/recommendation-basis.md) |
| Authoring formats: acceptance-criteria format and diagram dialect by artifact kind, read by `/planning:interview`, `/planning:prd`, and `/planning:design` | [`lib/references/authoring-formats.md`](../lib/references/authoring-formats.md) |
| Async round presentation: a waiting round is never re-sent; a returned result re-sends only the item it changed | [`lib/references/async-round-presentation.md`](../lib/references/async-round-presentation.md) |
| UI feedback on non-final UIs: the sandboxing host page, frame helper, note and controls schemas, and notes bridge app in `lib/ui-feedback/` | [`lib/references/ui-feedback.md`](../lib/references/ui-feedback.md) |

## Cross-platform contract

Windows, macOS, and Linux are supported unless a plugin explicitly declares a narrower, inherent
platform boundary. Consequently:

- build paths from documented anchors with platform path APIs;
- never assume Bash, `jq`, executable bits, symlinks, a package manager, or a browser is present;
- state a shell requirement and provide the supported Windows path when a shell script is unavoidable;
- keep tracked filenames, encoding, and generated output portable; and
- verify OS-sensitive changes on each supported platform, or record the manual-verification gap.

Optional platform integrations must degrade visibly and preserve the portable core result.

[Feature availability](https://code.claude.com/docs/en/feature-availability) is this contract's
canonical input: fetch it when a platform, provider, or plan question decides something, and restate
none of it here. A capability the platform itself does not ship on a supported OS is the platform's gap, never the "narrower, inherent
platform boundary" a plugin may declare. The plugin still owes a portable path.

That input carries two axes, model provider and subscription plan. The *host surface* a consumer
runs in, whether CLI, Desktop, an IDE extension, web, or mobile, is a third, read separately from
[Platforms and integrations](https://code.claude.com/docs/en/platforms) and the per-host pages it
indexes, cited and never restated.
It is a distinct axis because a host can withhold the plugin system itself rather than one
capability, and where no plugin loads there is no portable path for one to owe. Host-surface absence
is therefore neither a plugin defect nor a boundary a plugin may declare: the OS rule above governs
the three operating systems, and a plugin answers for its behavior on every host that loads it,
never for the hosts that do not. No Cursor-specific files ship. Cursor ignores hook events, tool
matchers and frontmatter tool restrictions that it does not map, so these never guard secrets,
tokens, accounts, or billing.

## Evidence and validation

Research precedes design. For Claude Code behavior, fetch the current official documentation in the
same work session; do not rely on memory or an old summary. For a dependency or architectural choice:

1. establish the requirement from repository standards and the consumer contract;
2. prefer the primary specification and maintainer documentation;
3. validate maintenance, adoption, security posture, platform support, and fit using current trusted
   sources when the choice is not dictated by the platform;
4. distinguish documented behavior, official precedent, local empirical evidence, and repository
   policy; and
5. record the source and verification date near a time-sensitive decision without copying volatile
   limits, prices, or version tables.

Validate the shipped behavior, not only the prose: manifest validation, deterministic tests, negative
path and prerequisite tests, local `--plugin-dir` smoke tests, and the repository's plugin contract gate.
Apply the standards principles of explicit behavior, fail-fast boundaries, idempotency, one mechanism
per concern, cross-platform operation, and stress-testing before presentation.

Run a test install (`claude plugin install` or `claude plugin marketplace add` with
`--scope local`) from a throwaway folder outside any git repository, never from a linked worktree.
Our install-and-test run saw a
local-scope install made from a worktree enable the plugin for every session in the main checkout
and outlive the worktree.

- **Pointer:** the probe is the install-and-test run in
  melodic-software/claude-code-plugins#6318 (Claude Code 2.1.289, WSL2), reported in #6375. When
  choosing where to run a local-scope install, fetch
  [Where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository)
  and [`--scope`](https://code.claude.com/docs/en/plugins/cli-reference#claude-plugin-commands) live.

## Instruction economy

Every standing instruction this marketplace ships costs every consumer context in every session, paid
whether or not the instruction ever fires: a CLAUDE.md line, a hook that corrects model behavior, a
skill's always-loaded listing text. (Whether a skill's description enters that
always-loaded listing at all is the invocation-mode choice, owned by the rubric at
[`lib/references/invocation-mode.md`](../lib/references/invocation-mode.md).) We keep a standing
line only if removing it would cause a mistake, and we delete or convert to a hook any instruction
the model already follows unaided. Pointer: for pruning standing instructions, see
<https://code.claude.com/docs/en/best-practices#keep-claude-md-short> and
<https://code.claude.com/docs/en/best-practices#what-you-can-stop-doing>. Anthropic reports applying
the same doctrine to Claude Code's own system prompt for the Claude 5 generation; no docs page
covers that (correlate with <https://claude.com/blog/the-new-rules-of-context-engineering-for-claude-5-generation-models>).
Context load is not the only budget. The human maintainer's cognitive load
is its sibling constraint, and the write-time doctrine budgeting both lives in
`docs-hygiene:write-for-agents`. Four rules follow:

- **Evidence-gated additions.** A new standing instruction requires the same failure seen more than
  once against the current model, never anticipation of a failure a past model had: a guard against
  an earlier model's weakness limits the next one. Name the evidence where the instruction is added
  (PR body or an adjacent comment). A rule added to a skill body, reference file or agent, which
  loads only on use, needs one observed failure or an eval case that fails without it
  ([evals](review/evals.md#where-and-on-what)).
- **Generation-triggered ablation.** At each Claude model release, not on a calendar, re-audit
  standing instructions against the new model (`harness-config:audit-instructions` for the static
  text-vs-doctrine pass, on any release; `harness-config:unhobble` for the empirical bare-baseline
  experiment, on a frontier release only) and delete what it no longer needs. This covers skill
  bodies and whole skills: when the eval cases that grade the result score no higher with the text
  than without it on the target models, remove the text or retire the skill. Generic advice no case
  can measure may go on the owner's approval. Safety rules, tool contracts, output formats and owner
  decisions stay until evidence for that exact rule says otherwise.
- **Evals outlive instructions.** Keep and extend per-skill evals until a model generation saturates
  them, then derive new ones from newly observed struggles. Deleting an instruction never deletes
  its eval; the eval is how the next deletion round proves itself safe.
- **The durable tier is exempt.** Deterministic policy hooks (gates that enforce team or safety
  policy regardless of model capability) and team conventions checked into git are the officially
  carved-out durable instruction tiers. Classify a hook before keeping it: a hook that
  enforces policy survives ablation; a hook that corrects model behavior is an ablation candidate
  like any prose instruction.

### Classifying a hook

This is the standing rubric for the classification the durable-tier rule requires, and the pass
any consumer repo can run over its own hook surface at each generation-triggered ablation. Score
every wired hook entry on two independent axes:

- **Mechanism**: what the hook does structurally, either deny-gate (blocks a tool call), context-injection
  (adds text to the model's context), deterministic-transform (edits an artifact, model not in the
  loop), or notification/infra (output goes to a human or a log, not the model).
- **Class**: why the hook exists. **Policy** (an invariant you would keep with a perfect model:
  security, team convention, irreversibility protection); **behavioral** (corrects model behavior a
  better model gets right unaided); or **hybrid** (both, and name the split explicitly, because the
  remediation is a trim or a narrowing, never whole-hook deletion).

Mechanism never implies class. A context-injection can be pure policy (relaying a linter's measured
findings), and a deny-gate can be behavioral (a block whose predicate is a guess about model
competence rather than a checkable invariant).

One nuance matters most. A hook with a *behavioral purpose* but a *non-derivable ground-truth
oracle*, such as diffing written flags against a binary's live `--help`, globbing the live plugin tree
after a rename, or querying git history for a path's disappearance, is a keep, not an ablation
candidate. It corrects hallucination with machine ground truth no model can know unaided, so "it
corrects the model" alone is never the delete criterion; "the model could derive this itself" is.

Remediation applies the same evidentiary rigor to removal that **Evidence-gated additions** above
requires for addition: config-disable first where a kill switch exists, delete only with recorded
rationale; a hybrid gets its behavioral surface trimmed while its policy residue stays; and the
security carve-out below overrides every row of the rubric.

Model-capability claims never relax the security posture. Current models resist prompt injection
better than earlier ones, but not completely;
the [plugin-acceptance security review](adr/0158-review-every-new-trust-surface-of-a-plugin.md)'s deny-by-default stance on egress and trust delegation is policy, not a model-era
workaround, and stays regardless of model generation.

The complementary task-design doctrine says to describe the task, guardrails, and exit criteria,
to give the model a way to verify its own work, and to skip step-by-step procedure. It is already this marketplace's
encoded practice: the `verification`, `planning` (goal conditions), `tdd`, and `testing` plugins are
its implementation, and need no new mechanism on its account.

Two further axes, neither implied by the rubric above:

| Question about a hook | Answer |
|---|---|
| Does it fire by default? | A default-on guard earns its place by measured precision, and loses it to observed false positives with no true positive; after it ships, [hook precision](../lib/references/hook-precision.md) turns each false positive into a stay-quiet test |
| May a `PreToolUse` hook silently rewrite tool input? | No: a `PreToolUse` hook denies or asks and never pairs `allow` with `updatedInput` (only `"ask"` may carry `updatedInput`, except the owner-approved narrow correction with no decision in `block-foreground-wait` and `block-pr-poller`) |
| Does it belong in this plugin, or its own? | Class A (the hooks are the plugin: removing them leaves a shell) and Class B (the hook is the feature mechanism: a split severs the feature from its implementation) never split; only Class C (hooks adjunct to a skill surface) is a candidate, and a candidate still argues its own case against a second plugin to install and keep in step. The per-hook `<name>_enabled` switches already let a consumer keep a Class C plugin's skills without its hooks. The case for a split: hooks run only while the whole plugin is enabled, so a hook wanted in every session brings every skill listing with it. Split only when neither the hooks nor the skills need the other. The hooks go to `<name>-hooks`, and the skill plugin keeps its name, because that name prefixes every skill command. Neither lists the other in `dependencies`: a disabled dependency stops its dependent loading, which would couple the two again |

## Fresh-eyes checkpoints

A context that produced work is structurally the weakest place to judge that work, because the reasoning
that made a mistake plausible is still active and a self-check inherits the bias. This section is the
authoring-time form of upstream's fresh-context review guidance, applied where an invoker cannot be
relied on to remember it.

- **Pointer**: when deciding whether a dispatch shape sees the parent conversation, fetch
  <https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents> live; for
  fresh-context review, fetch
  <https://code.claude.com/docs/en/best-practices#review-against-your-spec>,
  <https://code.claude.com/docs/en/best-practices#give-claude-a-check-to-run>, and
  <https://code.claude.com/docs/en/best-practices#run-sessions-in-parallel> live.

The rule: **check finished work once, at completion, against written criteria.** A script decides
every criterion it can; one fresh-context subagent, generic or named and never a fork, judges the
rest. A step before completion gets no reviewer of its own: a draft, a phase or a section that the
same run goes on to change is judged as part of the finished work. Whether the check runs is the
consumer's [verification level](../lib/references/verification-level.md); the default, `light`, skips it.
Three kinds of finished work take the check:

- **author-verifier**: a change the same context authored (a verification skill confirming its own
  session's implementation);
- **plan-attacker**: a plan the same context helped shape, before it is handed to implementation;
- **self-grade**: the same context's output scored against criteria (a quality gate in self mode).

These stay at every point they guard, whatever the completion check found: the merge gate and the
pull request lanes, a security review, a review or consent step before a destructive, irreversible
or outward-facing action, and a check on untrusted input. So does a pass that produces the skill's
own deliverable, such as a scan that verifies the findings it reports
([exempt skills](../lib/references/verification-level.md#exempt-skills)).

A skill that still reviews its own intermediate steps loses those reviews when it is next edited,
under the [eval policy](review/evals.md) for cuts. The owner approved this rule on 2026-12-22 in
place of one fresh-context check per judging step.

The delegation target has an independence ladder: a same-vendor fresh context removes the session's
reasoning but can still share the model's blind spots; a different-vendor advisor removes both. Where
the verdict is high-stakes and correlated blind spots are the risk, a checkpoint site prefers a
cross-vendor advisor **when one is enabled and set up**, for example the `external-agents` plugin's Codex skill, when its documented surface can take this artifact, invoked per its own docs, with the fresh-context same-vendor subagent as the
stated fallback, never a route to a command that may not resolve. That reference is optional
collaboration, so it carries the presence-gate-plus-fallback shape
([seam phrasing](../lib/references/seam-phrasing.md)) at each site that instructs it; an advisor
plugin external to this marketplace is never a manifest dependency. Invocation mechanics such as
synchronous waiting, diff-base selection, and which artifacts a surface can judge are the advisor
plugin's own documentation's concern. A checkpoint site names the capability and the fallback,
never the advisor's command flags, which drift against the surface their owner evolves.

What does not need it: a criterion a script decides (context cannot bias its pass or fail; what the
script leaves unchecked, such as scope creep, belongs to the completion check), and judgment over
external input the context did not produce (triage of another author's issue or PR).

### Non-author verdicts across stages

Skills cite this rule instead of restating it.

1. **Every verdict that lets work move on comes from a non-author.** The completion verdict, a
   review finding, and the evidence a merge relies on each come from an agent or session that did
   not write the change being judged. An author's own read of an intermediate step is not a verdict:
   nothing downstream may cite it as one.
2. **Tests under TDD stay with the implementer.** The agent writing the code may also write its
   tests, red then green, in the same context. Giving tests to one session and code to another is a
   choice a consumer can make, not a default this marketplace imposes.
   - **Pointer**: when a consumer weighs splitting tests from code across sessions, fetch
     <https://code.claude.com/docs/en/best-practices#run-sessions-in-parallel> live.
3. **The non-author verdict on implementation comes once, at completion.** In
   `/implementation:implement` and `/implementation:implement-dispatch`, each phase passes the
   build and test gate, and one fresh-context verifier judges the whole run's diff against the
   plan's acceptance criteria at completion. A phase gets its own verifier only by opt-in: a plan
   `Verify: per-phase` line, `verification: strict`, or `verify_mechanical_phases: true`, which
   sends every phase, mechanical ones included, to the verifier at its boundary.
   - **Pointer**: `/implementation:implement-dispatch` Gates, its `verify_mechanical_phases` setting.
   - **Recheck trigger**: that setting is renamed or removed, or the completion verifier stops
     covering every phase without a per-phase verdict.
4. **The testing plugin's judge pass is the precedent.** `/testing:audit --judge` hands the tests a
   change created or changed to a fresh-context subagent on another model class, so the session
   that wrote a test never grades it.
   - **Pointer**: the judge pass section of `/testing:audit`.
   - **Recheck trigger**: the pass is renamed or removed, or the judge stops running in a context
     separate from the session that wrote the tests.

## Delegation mechanics

How a fresh-eyes checkpoint dispatches. The mechanics live here once; a checkpoint site states its
judgment and its target, never re-derives these rules.

### Dispatch ladder

The default worker is a **generic fresh-context subagent carrying rich inline instructions**: the
task, the artifact, the criteria, and the output shape all travel in the dispatch prompt, because
the worker is a non-fork subagent, chosen for the independence a
[fresh-eyes checkpoint](#fresh-eyes-checkpoints) needs (Pointer: when choosing between a fork and a fresh
subagent, fetch <https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents>
live). A skill may prefer an enabled **named agent** on the next rung,
but only when the named-agent bar below is met, and the site always states the generic fallback
(presence-gate-plus-fallback, [seam phrasing](../lib/references/seam-phrasing.md)). The top rung, for
high-stakes verdicts where correlated model blind spots are the risk, is a **cross-vendor advisor**
when one is enabled, on the same presence-gate shape with the same generic fallback.

Those rungs are one choice among the platform's parallelism surfaces;
[run agents in parallel](https://code.claude.com/docs/en/agents#choose-an-approach) is the
canonical upstream comparison of all of them. Why the fleet takes the subagent rung today rather than agent
teams or cross-session messaging is recorded once in the [gate runs](#recorded-gate-runs). Re-derive
from that table's triggers instead of re-arguing it at a checkpoint site.

### Inline-template conventions

A dispatch prompt at any rung:

- says **fresh-context** work is expected: the worker judges the artifact it is handed, with no
  access to the reasoning that produced it;
- hands over the **artifact, not the story**, meaning the diff, file, or plan itself, never the authoring
  session's rationale, which would re-import the bias being removed;
- **degrades when absent**: a preferred named agent or advisor that is not enabled routes to the
  generic fresh-context subagent, never to a command that may not resolve; and
- **bounds what counts as a finding**: correctness and the stated requirements, everything else
  optional. An unbounded adversarial prompt returns many low-value findings at full cost, and chasing
  every reported gap over-engineers the work. Pointer:
  <https://code.claude.com/docs/en/best-practices#review-against-your-spec>.

### Named-agent bar

A named agent is earned, not default: **the same worker with the same instructions dispatches from
multiple sites (or repeats via description-triggered direct invocation) and a model pin, an effort
pin, or an enforced tool restriction is required.** Otherwise the generic subagent with inline instructions
is the simpler, equally independent form. On tool cages: an allowlist that includes Bash bars
Edit/Write and recursive spawning but is **not read-only**, because Bash can write. State what the cage
actually enforces, never "read-only" (Pointer: for plugin agent frontmatter, see
<https://code.claude.com/docs/en/plugins/components#frontmatter-fields-in-plugin-agents>).

**Settings we leave alone** (owner decisions). An agent's `description` changes only when that agent runs
too often or too rarely, never in one pass. Fork mode keeps its default until a measured session shows the
lead waiting on its subagents, and self-review subagents are curbed only on measured cost. The spawn-depth and
concurrency caps keep their defaults ([#22000](https://github.com/melodic-software/claude-code-plugins/issues/22000)).

**Exception: `planning:plan-reviewer`.**

- **Decision:** this agent departs from three defaults on purpose. Bar: it has one dispatch site,
  `/planning:plan` Step 3, and its description says not to invoke it directly, so the
  multiple-sites clause is unmet; the pin clause carries it, because we keep this one review's level
  in the definition: the pin sets it, and `/planning:plan` passes no per-call `effort` (a passed
  value would replace the pin), so no call site can drift from it. For the same
  reason the Step 3 site names no generic fallback: the plugin ships the agent, so there is
  nothing to presence-gate. Effort: it pins `effort: medium`, not the `high` that a
  consequential-verdict lane pins, because its pin bounds cost; the brevity line and `maxTurns`
  bound it further. Model: it inherits the session's model, the tier the plan was written at, so it
  meets the [Capability tiers](#capability-tiers) rule that a judgment verdict is never on a weaker
  model than the work it checks.
- **Pointer:** the frontmatter of `plugins/planning/agents/plan-reviewer.md` (`model`,
  `effort`, `maxTurns`) and `/planning:plan` Step 3 (its create route);
  [#4256](https://github.com/melodic-software/claude-code-plugins/issues/4256), which measured a
  nested plan review at 31.6 minutes and 277k tokens at session effort; the closing comment on
  [#4849](https://github.com/melodic-software/claude-code-plugins/pull/4849), which kept
  `opus` until the definition moved to `inherit`; when weighing a per-call level against the pin, fetch
  [subagents: choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level)
  live.
- **Recheck trigger:** a second dispatch site or direct use appears (the exception then ends), the
  Step 3 dispatch starts passing `effort`, that section changes how a per-call `effort` ranks against
  the `effort` field or which spawns honor it, or the agent's `model` or `effort` changes.

**Exception: `planning:upload-reader`.**

- **Decision:** this agent has one dispatch site, the Trust section of the `/planning:interview`
  shared lane, and its description says not to invoke it directly, so the multiple-sites clause is
  unmet; the enforced tool restriction carries it. An upload is a file no one has reviewed, and the
  `Read`-only tools list limits what a planted instruction can do if the reader obeys it: the agent
  cannot write, run commands, fetch, or spawn agents. Inline instructions can only ask a generic
  subagent not to use a tool, so only a definition's `tools` list enforces the restriction. The site names no generic fallback: the plugin ships the agent, so there is nothing to presence-gate.
  Model: the reader runs on `opus` or stronger, so it holds up against text trying to steer it; the
  definition inherits and the site passes `model: opus` when the session runs below that (see
  [Model floors](../lib/references/model-floors.md)). Effort: the site passes none, so the pin holds;
  `medium` bounds one file's read, and `maxTurns` bounds it further.
- **Pointer:** the frontmatter of `plugins/planning/agents/upload-reader.md` (`tools: "Read"`,
  `model: inherit`, `effort: medium`, `maxTurns: 12`) and the Trust section of
  `/planning:interview` (its shared lane); for how a `tools` list withholds
  tools, fetch
  [create custom subagents: available tools](https://code.claude.com/docs/en/sub-agents#available-tools)
  live.
- **Recheck trigger:** a second dispatch site or direct use appears (the exception then ends), the
  shared-lane dispatch drops its `model` floor or starts passing `effort`, that section changes how a `tools` list
  withholds tools, or the agent's `tools`, `model` or `effort` changes.

### Capability tiers

Four rules decide a lane's model, applied in this order:

1. **Self-check, then effort, then a second model.** A lane that falls short first gets a check of
   its own output (a test, build or script), then a higher effort; a second model enters last,
   starting at a lower effort than the first model reached.
2. **Use one model at lower effort unless the work is bulk and independent.** A dependent chain, or
   work that fits one context, stays on the coordinating model. Only a fan-out of independent items
   delegates to a cheaper worker model.
3. **A judgment verdict is never on a weaker model than the work it checks.** An equal model is
   valid.
4. **A cheaper checker is acceptable only when an objective failure signal backs it**, because a
   checker that passes bad work lets those failures through unseen.

- **Pointer:** for rule 1, see
  [optimizing for cost and intelligence: compare models on cost per task](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#compare-models-on-cost-per-task)
  and [tune effort](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#tune-effort),
  with the self-check step first from
  [which Claude model should you build with: latency against accuracy](https://claude.dev/blog/which-claude-model-should-you-build-with#latency-against-accuracy);
  for rule 2,
  [orchestrator strategy: delegate bulk work](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#orchestrator-strategy-delegate-bulk-work);
  for rule 3, the advisor capability rule in
  [advisor tool: model compatibility](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility);
  for rule 4,
  [re-run failures at higher effort](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#re-run-failures-at-higher-effort).
- **Judgment:** the advisor rule constrains an API advisor and executor pairing; applying it to a
  subagent verdict and the work it checks is our reading, not a source statement. What counts as an
  objective failure signal under rule 4 (a build, a test run, a schema or exit-code check) is also
  our judgment.

An implementation phase the plan routes `sonnet` as well-scoped drops one tier, to
`implementation:scoped-implementer` at `medium` effort, the [effort floor](#effort-floor); unrouted
or complex phases stay on `implementation:implementer` at the strong tier.

Every agent definition in this repository pins `model`, so the heavy default is explicit. Where an
agent that omits it lands is in [multi-agent's keys](../plugins/multi-agent/reference/config.md#keys).
Consumers hold one global subagent model knob, `CLAUDE_CODE_SUBAGENT_MODEL`, set through the
settings `env` map. The frontmatter pin is our structural binding, and no tier in this repository is
left to that knob.

- **Pointer:** when a design depends on where the knob ranks against frontmatter and a
  per-invocation `model`, fetch
  [subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model) live; for
  the `env` key, fetch [settings reference: `env`](https://code.claude.com/docs/en/settings-reference#env) live.

**Decline `CLAUDE_CODE_SUBAGENT_MODEL_FORCE`.** We do not set it, and we treat a consumer who sets
it as having opted out of the tier ladder above.

- **Pointer:** when a consumer asks whether the tier ladder holds with the force switch set, fetch
  [subagents: run every subagent on one model](https://code.claude.com/docs/en/sub-agents#run-every-subagent-on-one-model)
  and its row on [environment variables](https://code.claude.com/docs/en/env-vars#variables) live.

Plugin `userConfig` is no per-plugin model surface. We read its options as typed options with no
model semantics, so doctrine travels by authoring-time conformance in each skill, not runtime
configuration. No plugin in this repository ships a mod `agent.spawn` hook for model routing
(Pointer: when weighing spawn-time model routing, fetch
[plugin manifest reference: user configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
and [subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model) live).

The tier table names Claude Code aliases, never model versions, so a release that moves an alias
needs no edit here. Which model each alias resolves to is read live from the model page, and it
differs by provider: the same alias can name an older model on a cloud provider's platform than on
the Anthropic API.

For generic agents in a multi-agent run, the per-role defaults built on these rows live in `plugins/multi-agent/reference/defaults.yaml`.

| Tier | Alias |
|---|---|
| Judgment verdict (never weaker than the work it checks) | `opus`, or the tier of the checked work when that is higher, with `fable` the rung above |
| Mechanical work an objective failure signal backs | `sonnet` |
| Bulk mechanical sweeps | `sonnet` |

No row names `haiku`: the [routing rubric](../plugins/multi-agent/reference/routing-rubric.md) owns
when a role may route to it and the effort it then runs at.

- **Pointer:** for what each alias resolves to on each provider, see
  [model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases). For
  where the `sonnet` row's model fits against `opus`, see the
  [models overview: compare models](https://platform.claude.com/docs/en/about-claude/models/overview#latest-models-comparison)
  and [model config: available models](https://code.claude.com/docs/en/model-config#available-models).
- **Recheck trigger:** any new model on Claude Code's model page.

Row 1 is relative to the checked work by construction: a verdict on work done at the top tier runs
at that tier, since there is no rung above it. The cost ordering behind the rows is
upstream-owned and is not restated here (Pointer:
[pricing: model pricing](https://platform.claude.com/docs/en/about-claude/pricing#model-pricing)).
No row binds a model that is not generally
available to the fleet.

**Override points.** The rows are repository defaults; a personal routing preference belongs in the
operator's own user-scope settings, never in this table. From narrowest to widest reach: a dispatch
site passes the per-invocation `model` (upward only for a verdict, per the rule above); an agent
definition's `model` frontmatter sets that agent's default; `CLAUDE_CODE_SUBAGENT_MODEL` sets the
default for subagents nothing else binds; `ANTHROPIC_DEFAULT_OPUS_MODEL`,
`ANTHROPIC_DEFAULT_SONNET_MODEL`, `ANTHROPIC_DEFAULT_HAIKU_MODEL` and
`ANTHROPIC_DEFAULT_FABLE_MODEL` pin which model an alias resolves to; and an `availableModels`
allowlist bounds every one of them (below).

- **Pointer:** for the alias-pinning variables, see
  [model config: environment variables](https://code.claude.com/docs/en/model-config#environment-variables);
  for the allowlist, see
  [model config: restrict model selection](https://code.claude.com/docs/en/model-config#restrict-model-selection).
- **As of:** 2026-10-01.
- **Recheck trigger:** the model page adds or removes an alias or an alias-pinning variable.

That ladder is a cost ordering, and one capability does not travel down it: **interleaved thinking,
a thinking block between tool calls rather than only before the first and after the last.** We treat
it as a per-model capability that the bottom tier's alias may lack, and resolve which models have it
from the live roster, never from this file.

- **Pointer:** for which models interleave, see
  [thinking: interleaved thinking](https://platform.claude.com/docs/en/build-with-claude/thinking/interleaved#how-interleaved-thinking-works) ([availability](https://platform.claude.com/docs/en/build-with-claude/thinking/interleaved#feature-availability));
  for how Claude Code records the capability for a pinned model, see
  [model config: customize pinned model display and capabilities](https://code.claude.com/docs/en/model-config#customize-pinned-model-display-and-capabilities).

The dispatch consequence, phrased as capability rather than family name so it survives an alias
moving under it: **require interleaving only where extended reasoning between tool results decides
the next call, meaning a mid-sweep judgment that has to change what gets called next. A task that chains
calls, or that reasons over its results at the end, does not need it.** We read the capability as
adding deliberation at that point, not as a condition for chaining tool calls or for acting on a
tool result (same pointer). So the bottom tier row stands for bulk mechanical sweeps and for
straightforward triage or research passes that decide at the end; the case it does not cover is a
fan-out whose worth is deliberating partway through, where the next call must change because of
what the last one returned.

The **dispatch-site** tier enforcement is structural at two binding sites:
`plugins/implementation/agents/implementer.md` and
`plugins/implementation/agents/phase-verifier.md` (both bind the loop-lane convention's strong-tier
current alias; raise the pair together, and note frontmatter binds a floor, since the per-phase
raise above it stays a per-invocation override at the dispatch site). That pair is the binding, not the
recheck list: the tier table's recheck trigger re-audits **every** agent-frontmatter `model` value
in this repository, which `git grep -n '^model:' -- 'plugins/*/agents/*.md'` enumerates rather
than any list restated here. Outside the pair, `plugins/implementation/agents/scoped-implementer.md` binds
the balanced tier at `medium` effort, the [effort floor](#effort-floor), and runs only plan-routed
well-scoped phases, dispatched with an explicit per-invocation `model`.

A consumer can lose that floor under an enterprise `availableModels` allowlist. We treat no lane's tier as self-enforcing under an allowlist, so a design whose correctness
needs a tier needs a mechanism that is not a frontmatter pin.

- **Pointer:** when a consumer runs under an allowlist and a lane's tier matters, fetch
  [model config: restrict model selection](https://code.claude.com/docs/en/model-config#restrict-model-selection)
  and [subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model) live
  for how a blocked pin resolves on each surface.

### Effort tiers

Effort routes per lane the way model does: a skill or agent pins `effort` in its frontmatter where
its work needs a level other than the session's. The ladder itself (level names, which models
support effort, each model's default, and what happens to a level a model lacks) and how a pin ranks
against the session, the `CLAUDE_CODE_EFFORT_LEVEL` environment variable and an effort cap are
upstream-owned: resolve them from the model page at decision time, never from this document.

- **Pointer:** for the levels each model supports and its default, see
  [model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level);
  for how a frontmatter pin ranks against the session, the variable and a cap, see
  [model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level);
  for the field itself, see
  [skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference).

We treat a lane pin as guidance, not a forced amount: a turn whose thinking differs from what the
pin suggests is not a pin misfiring. Authoring conformance follows: pin the lane, then let
allocation vary per request instead of writing prose that tries to force it uniform (Pointer: when a
lane's thinking looks off its pin, fetch
[adaptive thinking: what adaptive thinking does](https://platform.claude.com/docs/en/build-with-claude/thinking/adaptive#how-adaptive-thinking-works)
live).

Lane rules (recheck trigger: any new model on Claude Code's model page, or a model change on any
pinned lane, because each model maps level names to its own depth, so one name does not mean the
same depth on two models):

- **Consequential-output lanes with a frontmatter surface pin `high`**: verdicts, and research
  that feeds decisions, wherever the lane is a named agent or a skill doing that work in its own
  context. The pin exists so the lane does not silently degrade inside a session tuned down for
  cost (the pointer above covers how a pin ranks against the environment variable). The pin is not
  relative: on a model whose own default sits above `high`, it caps the lane below that model's
  default, and the recheck trigger above exists exactly for this. The reach is the mechanism's, not
  the rule's: a generic Agent-tool dispatch gets the lane's level only when its call passes one,
  which a call site can forget, and we treat a fork as running at the session level with the session
  baseline as its floor (Pointer: when a dispatch needs its own level, fetch
  [subagents: choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level)
  live), and promoting such a lane to a named agent is how it gains the pin (a
  required effort pin satisfies the named-agent bar's pin clause). The named agents that pin `medium`
  instead, and why, are listed under [pinned agents](#effort-tiers). An orchestrator skill
  whose consequential work executes in generic dispatches does not rely on its own pin to reach
  them (the skill-pin record below), so each generic dispatch call must pass the level, and the cache
  caveat below still applies.
- **Read-only bulk mechanical sweeps may pin `low`.** We allow it where speed and cost matter more
  than depth, subagent sweeps included, and never for a lane that changes code, verifies a
  change, or does work likely to hit edge cases (the [effort floor](#effort-floor)). Never on the
  `haiku` alias: the [routing rubric](../plugins/multi-agent/reference/routing-rubric.md) owns
  whether a lane may route there and at what level. The two ladders also do not compose uniformly on
  that alias: across providers (Anthropic API, Amazon Bedrock, Google Cloud Vertex AI, Microsoft
  Foundry, and Claude Platform on AWS), the `haiku` alias can resolve to model revisions with
  different effort-level support, so a single effort pin does not guarantee the same depth across
  all operators (Pointer: when a lane weighs a pin on the `haiku` alias, fetch
  [model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases) and
  [model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level)
  live; for what a lower level trades away, see
  [effort: how effort works](https://platform.claude.com/docs/en/build-with-claude/effort#how-effort-works).
  Recheck trigger: any provider changes which model revision the `haiku` alias resolves to, or
  changes effort-level support on `haiku`).
- **Every other named agent pins the level its work's task row gives it**, never below `medium`
  for code-changing or verifying work (the [effort floor](#effort-floor); the per-pin rows under
  pinned agents name each row). Only a skill with no consequential output omits the pin and
  inherits the session level. A pin is a design-time choice made once for that lane; the session
  level belongs to the user, who overrides a pin through the [override levers](#effort-tiers).
  - **Pointer:** for which level fits which kind of work, see
    [model config: choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level);
    the two posts under the source conflict below are correlate notes only.
  - **Source conflict:** the older effort post,
    <https://claude.com/blog/claude-model-and-effort-level-in-claude-code> (correlate only), and
    model config's choose-an-effort-level section, joined by the newer effort post,
    <https://claude.dev/blog/spending-your-effort/> (correlate only), disagree on whether effort is
    a general preference or a per-task choice.
- **No lane pins `max` or `xhigh` without eval evidence.** We treat `max` as the costliest level
  and `xhigh` as the next, and a lane measures the gain from either before pinning it. The effort
  page's levels for the current models no longer stand in for that measure: they ask for a gain
  measured on your own evals before stepping above `high`, or for an effort sweep on them (read
  2026-11-21). The `code-xhigh` profile in
  [`pr-pipeline.yaml`](../config/pr-pipeline.yaml) predates this rule and holds until its effort
  evidence is measured. We check a pinned
  lane's runs for a level set too high or too low (Pointer: when choosing or reviewing a lane's
  level, fetch
  [effort: effort levels](https://platform.claude.com/docs/en/build-with-claude/effort#effort-levels)
  and
  [cut spend without losing quality](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#cut-spend-without-losing-quality)
  live).
- **Sweep model and effort together before raising either.** A lane outgrowing its level tests the
  newer model at lower effort before pinning the old one higher, on its own evals. Cross-model
  economics and the flat-curve reading live in the fable-5 pack's prompt-caching reference
  (`plugins/playbooks/reference/prompt-caching.md`, "Request assembly"); current prices resolve
  through the `claude-api` skill at decision time.
- **Effort is the first lever in either direction; steering prose is the second.** We set the
  level to fit the lane's work and add prose only where that level still falls short (Pointer:
  for why, see
  [adaptive thinking: set how readily Claude thinks](https://platform.claude.com/docs/en/build-with-claude/thinking/adaptive#set-how-readily-claude-thinks)).
  Both directions: shallow output from a pinned-`low` lane raises the lane's
  effort instead of adding prompt text, and a lane thinking more than the work needs lowers the
  pin before any prose telling the model to think less. A lane that must hold its level for latency
  is the one case that reaches for steering prose first, and it keeps that prose only after
  comparing a sample of runs with and without it, because wording moves the result less
  predictably than a level does. Authoring a lane's prose against its own pin, in either
  direction, is the inversion this rule exists to catch.
- **Cache caveat.** For whether an effort change keeps the cache on a given model and route, read
  [prompt caching: changing effort level](https://code.claude.com/docs/en/prompt-caching#changing-effort-level)
  first. Where that section says the cache is lost, we pick a lane's level once and keep it, steer
  per message when one turn needs more or less, and move configuration only between tasks. Where
  it says the cache is kept, that rule does not apply, but we design no lane that depends on that
  path. Two expectations hold either way: a skill pin firing mid-session counts as cache-costly
  for the main conversation, since how the harness assembles that request is unconfirmed, while a
  subagent pin touches only the subagent's own requests; and a pin equal to the model's own
  default changes nothing, so a pin that only documents the default costs nothing.
  - **Pointer:** for Claude Code's handling, see the section above; for the API side, see
    [thinking context and caching: prompt caching](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/context-and-caching#prompt-caching).

**Pinned agents.** Every named agent in this repository that sets its own `model` pins its effort, so
a session tuned down for cost does not silently cheapen a worker. Most `model: inherit` agents pin
neither; the ones that pin an effort are in the per-pin rows below. Each of the others leaves the
model to its dispatcher (a workflow's role map, a CI lane, or a per-call value), and so leaves the
level to that dispatch or the session. Every other agent pins the level its lane rule above gives it. In
`plugins/implementation`, `phase-verifier` pins `medium` (measured exception to the `high` review
rule, holding the `>= medium` verifier floor; see
[effort-calibration.md](../lib/references/effort-calibration.md));
`implementer` pins `medium`, because a phase brief is scoped feature work; and `scoped-implementer`
pins `medium`, because a plan routes only well-scoped work to it. The per-pin rows below give every
other
pin and its reason. No pin goes below `medium` except a read-only bulk mechanical sweep's (the lane
rule above), because in this repository's judgment a low-effort executor stops detecting that it is
stuck (the upstream pointers are under the [effort floor](#effort-floor)). A pin holds for every dispatch that passes no `effort` of its own
(see "Where per-task effort is set" below).

- **Pointer:** the agent definitions themselves, listed by
  `git grep -n '^effort:' -- 'plugins/*/agents/*.md'`, and `git grep -L` for the agents with no
  pin (all `model: inherit`, plus a test fixture under `plugins/harness-ops`);
  [#4253](https://github.com/melodic-software/claude-code-plugins/issues/4253) for the filed pin
  list; for the task rows, see
  [model config: choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level);
  for how a frontmatter pin ranks against the session, see
  [model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level)
  and the `effort` field in
  [subagents: supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields).
- **Recheck trigger:** any new model on Claude Code's model page, or a pinned agent's `model`
  changes, since a level name means a different depth on each model; the task rows change; a
  checker pinned `medium` misses a defect a `high` pin caught; or a maintainer changes or drops a
  named pin.
- **Sources partly agree:** model config's choose-an-effort-level section and the rule of thumb in
  the newer effort post, <https://claude.dev/blog/spending-your-effort/> (correlate only), put
  feature implementation on the same row, but the post's own feature loop implements at a lower
  level, which the [effort floor](#effort-floor) rules out for a code-changing lane. We pin both
  `implementer` and `phase-verifier` at `medium`: `implementer` follows model config's `medium`
  row, and `phase-verifier` holds the `>= medium` floor based on the paired verification sweep in
  [effort-calibration.md](../lib/references/effort-calibration.md). Model
  config is the source we follow, because a docs section outranks a blog post under the
  [skill review rules](review/skills-and-agents.md).

**Per-pin rows.** Each pinned agent outside `plugins/implementation` follows one row of model
config's effort-level table, read for the model its `model` alias resolves to. Review, verification
and verdict lanes follow the `high` row unless a recorded measurement overrides it (for example,
the worker lane's measured `medium` pin in `prompts/loops/models-effort.md` and
`placement-reviewer` below); well-specified
mechanical work follows the `medium` row.

| Agent | Model | Pin | Row | Why that row |
|---|---|---|---|---|
| `code-tidying` `comment-reviewer` | `inherit` | `high` | `high` | Review verdict: triages comments at or above the caller tier |
| `discovery` `explorer` | `sonnet` | `medium` | `medium` | Reads and indexes a scope it is handed |
| `discovery` `intent-tracer` | `opus` | `high` | `high` | Reconstructed rationale feeds decisions |
| `discovery` `research-verifier` | `opus` | `high` | `high` | Verdict on a research artifact |
| `discovery` `researcher` | `opus` | `high` | `high` | Research that feeds decisions |
| `instruction-placement` `placement-reviewer` | `inherit` | `medium` | `medium` | Placement verdict held to `medium` by the measured exception in [effort-calibration.md](../lib/references/effort-calibration.md) (holds the `>= medium` verifier floor; see `/instruction-placement:realign` for per-call overrides on older Opus models) |
| `performance` `go-faster-sweeper` | `inherit` | `medium` | `medium` | Checks each named area of the development process and records findings |
| `planning` `plan-reviewer` | `inherit` | `medium` | `medium` | A review lane held to `medium` by its [recorded exception](#named-agent-bar), not by the review rule |
| `planning` `upload-reader` | `inherit` | `medium` | `medium` | Reads and summarizes one uploaded file it is handed |
| `plugin-quality` `auditor` | `inherit` | `high` | `high` | Audit verdict |
| `review` `architecture-guardian` | `opus` | `high` | `high` | Review verdict |
| `review` `ci-log-auditor` | `opus` | `high` | `high` | Audit verdict on a CI run |
| `review` `code-reviewer` | `opus` | `high` | `high` | Review verdict |
| `review` `security-reviewer` | `opus` | `high` | `high` | Security verdict |
| `songwriting` `object-writer` | `opus` | `medium` | `medium` | Creative generation, which no row names; the `medium` choice is our judgment |
| `user-experience` `evaluator` | `opus` | `high` | `high` | Verdict on a UX artifact |

- **Pointer:** for the rows, see
  [model config: choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level);
  for the model each alias resolves to, see
  [model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases); for
  each model's default level, see
  [model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level).
- **Recheck trigger:** a row named in the table changes, the default effort of the model an agent's
  alias resolves to changes, or an agent's `model` or `effort` changes.

**Override levers.** We name three levers for a user who wants a pinned agent at another level.
`CLAUDE_CODE_EFFORT_LEVEL` sets one level for a whole session and replaces every pin, a spawn's
`effort` included. A Workflow script's `agent()` call passes `opts.effort`, and `opts.model`, for
that call alone, and an Agent-tool call that spawns a non-fork subagent passes its own `effort` for
that dispatch alone, replacing the pin. A `maxEffortLevel` setting or an organization effort cap
also limits every pin; how the caps combine is in
[multi-agent: hard cap](../plugins/multi-agent/reference/config.md#hard-cap).

- **Pointer:** for the variable, see
  [environment variables](https://code.claude.com/docs/en/env-vars#variables); for how a pin ranks
  against the variable and a cap, see
  [model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level);
  for the Agent-tool call, fetch
  [subagents: choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level) live.
  Our `/harness-ops:behavior-probes` cases in the `subagent` area, run on Claude Code 2.1.296,
  observed the variable outranking a spawn value and a spawn value outranking a pin; the docs
  scope the parameter to non-fork spawns, and no case probes a fork.
- **As of:** 2026-10-10.
- **Recheck trigger:** the variable stops replacing a frontmatter pin, the Agent tool's
  per-invocation `effort` stops overriding the `effort` field, or that section changes which spawns
  honor it.

Our Workflow probe: an explicit `opts.effort` or `opts.model` on an `agent()` call overrode the
named agent's frontmatter pin for that call, and omitting them kept the pin. No docs section
covers per-call effort for `agent()`; for the call itself, see
[workflows: what the saved script looks like](https://code.claude.com/docs/en/workflows#what-the-saved-script-looks-like).

- **Pointer:** probes `wf_1a471686-8a2` and `wf_5196f26b-e1f`, run on Claude Code 2.1.284 and
  2.1.285; no artifact is stored in this repository.
- **As of:** 2026-10-01.
- **Recheck trigger:** a docs page starts covering per-call effort for a workflow `agent()` call.

**Where per-task effort is set.** We set a task's effort through Workflow's per-call effort
option or the Agent tool's per-call `effort`. An Agent-tool dispatch that passes no `effort` runs a
named agent at its pin and an unpinned one at the session level; the docs scope the per-call
`effort` to non-fork spawns. A lane's `--effort` sets the session level, so it covers the orchestrator's own
turns and the generic dispatches that pass no `effort`; it does not move a named agent's pin.
Workflow scripts this repository ships, and the Agent-tool dispatches its skills write, never pass
an effort below a named agent's pin, and omit effort on a call to a pinned named agent to keep the
pin. A Workflow call that names no agent passes an explicit level, and so does a non-fork
Agent-tool spawn of an unpinned agent where the skill has resolved one.

- **Pointer:** for the `--effort` flag, see
  [CLI reference: CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags); for a
  subagent's `effort` field and its rank over the session level, see
  [subagents: supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields);
  when an Agent-tool call needs its own level, fetch
  [subagents: choose an effort level](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level) live.
  No docs page covers per-call effort for a Workflow `agent()` call; our Workflow probe above is
  the record.

**A skill's pin holds for the current turn and a forked subagent.** We treat a skill's frontmatter
`effort` pin as applying to the rest of the current turn and, with `context: fork`, to the forked
subagent, as the field's docs row scopes it. Our older probe saw a wider reach (every main turn while
the skill was active, and every dispatched subagent); that wider reach is unproven.

- **Pointer:** our probe, two headless sessions on Claude Code 2.1.285. Session
  `ec6654fe-076a-4c3d-970c-363339cb63b3` ran a throwaway plugin skill pinned `effort: high` under
  `--effort low` and ran at `high` on three main turns and two subagent turns; control session
  `908560cb-3f30-4157-a672-5e00112bba0a` ran without the pin and stayed at `low` throughout. The
  throwaway plugin no longer exists, so the session ids are the artifact. For the skill field, see
  [skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference);
  its row scopes the pin to the rest of the current turn and, with `context: fork`, to the forked
  subagent. No docs page covers a subagent dispatched without `context: fork`.
- **Status:** the documented scope above is current. The probe's wider reach is UNVERIFIED: both
  triggers below fired (2.1.316 and the docs row, seen 2026-11-01) and the probe has not been re-run.
- **As of:** 2026-09-29.
- **Recheck trigger:** the Claude Code CLI version moves past 2.1.285, or a docs page starts
  covering pin propagation to subagents.

**Configurability gap.** No per-agent user setting exists: a user cannot move one named agent's pin
without editing its definition, and we have not confirmed that a plugin `userConfig` value can
reach an agent's `effort` field. We record this as a gap against
[configuration ownership](#configuration-ownership-and-scope), not as a design choice.

- **Pointer:** for plugin options, see
  [plugins reference: user configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration);
  for the agent field, see
  [subagents: supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields).

**Thinking mode and effort level are separate settings.** We keep the `thinking` mode and
the `effort` level apart: `adaptive` is a thinking mode, never an `effort` value, and a frontmatter
`effort` field is where that mix-up is reachable, because the two share vocabulary. A pin is not a
spend ceiling: we treat effort as guidance, so a lane lowers `effort` to spend less, and a hard cap
is imposed by whoever builds the request, never by a lane's frontmatter.

- **Pointer:** when a lane needs a hard spend cap, fetch
  [thinking and effort](https://platform.claude.com/docs/en/build-with-claude/thinking/reference/configuration#thinking-and-effort),
  [subagent frontmatter](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields)
  and [skill frontmatter](https://code.claude.com/docs/en/skills#frontmatter-reference) live.

Checking the value set mechanically stays deferred, because a lint rule's source of truth is the harness's
own accepted-value list, which this section deliberately does not restate.

Session-level effort is the consumer's own setting and out of plugin scope. Plugins never set
session effort. A plugin may advise a session level for a phase of work, but it never changes the user's
session level or saved level (Pointer: for how a level is set and saved, see
[model config: set the effort level](https://code.claude.com/docs/en/model-config#set-the-effort-level);
for the ultracode setting, see
[model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level)).

One exception, scoped to frontmatter: a skill or agent may pin `effort`, because we treat a
frontmatter pin as the lane's own level, not a change to the user's session or saved level.

- **Pointer:** when a pin's reach matters, fetch
  [skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference) and
  [subagents: supported frontmatter fields](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields)
  live.

### Effort floor

Code-changing or verifying work runs at `medium` effort or above, on every model that supports
effort. Where this repository sets effort, in an agent's or a skill's frontmatter, a lane that
changes code or verifies a change never pins below `medium`; `low` is only for chat-like exchanges
and read-only mechanical work. The floor is stated as a level, not a model, because an alias can
resolve to a model with a different default, or with no effort support, depending on the provider
and the release.

- **Pointer:** for which models support effort and each one's default, see
  [model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level);
  for what each level fits, see
  [model config: choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level);
  for what each alias resolves to per provider, see
  [model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases).

### Workflow authoring convention

A Workflow script this repository ships follows these rules;
`plugins/review/workflows/fanout-sweep.js` is the reference.

- **Routing through the multi-agent plugin.** Aliases only, roles through `args.roles` with a
  `single` variant for a one-agent stage and a `fanout` variant otherwise, built-in fallbacks when
  `args.roles` is absent, `inherit` meaning omit `opts.model`, and an explicit `effort` on every
  generic `agent()` call are owned by
  [multi-agent: how a workflow uses it](../plugins/multi-agent/README.md#how-a-workflow-uses-it) and
  the [keys](../plugins/multi-agent/reference/config.md#keys); read them before writing a script's
  routing. A script that runs on its fallbacks logs that they applied.
- **Named agents keep their pins.** A call by `agentType` passes neither `model` nor `effort`, and
  the role map does not govern it. The exception is a named agent whose definition inherits the
  model and pins no effort, used only to narrow a stage's tools: the call passes the role's variant
  as a generic call would.
- **Fan-out frontier guard.** A stage that runs more than one agent never runs on a frontier model;
  the rule, its default and its opt-out are owned by
  [multi-agent: the fan-out guard](../plugins/multi-agent/reference/config.md#the-fan-out-guard).
- **Wave caps plus one retry.** A fan-out runs in waves of `args.maxConcurrent`, with a small
  default, and retries a thrown dispatch once. A `null` result is final and is reported by name.
- **Unattended runs stay small,** because upstream decides which runs pause at a usage limit
  (pointer below).
- **Pointers, not restated limits.** Concurrency, agent caps and the size guideline are read from
  the workflows page, never copied into a script or its docs.

- **Pointer:** for the usage-limit pause, see
  [workflows: when a run hits your usage limit](https://code.claude.com/docs/en/workflows#when-a-run-hits-your-usage-limit);
  for the runtime limits, see
  [workflows: behavior and limits](https://code.claude.com/docs/en/workflows#behavior-and-limits);
  for how a script's model ranks, see
  [workflows: cost](https://code.claude.com/docs/en/workflows#cost).

### Declared patterns

Conformance is declared in the skill text itself, in one of two greppable forms: **delegation
wording** (the POSIX ERE `fresh[- ]context` on a line that also names the worker or dispatch,
plus the ladder conventions above) or an **exemption directive** (`<!-- fresh-eyes-exempt: <class> -- <reason> -->`, closed class set
`deterministic-gate` | `external-input` | `deferred`). The mechanical contract, covering grammar,
classes, canonical wording, and check semantics, is owned by `/skill-quality:check`, whose conformance check
points third-party authors at that spec; this section carries the rationale and defers the spec
there (convention-registry row above). The declaration anchors in each skill's own scanned files
even when the judgment mechanics live in a plugin-level shared spoke, because the generic checker
cannot assume a plugin layout.

## Authoritative references

`https://code.claude.com/docs/llms.txt` is the authoritative self-updating list of official
pages, and [`docs/official-docs.md`](official-docs.md) holds this repository's rules for citing
them. The list below names the pages this document rests on and the topics we read each one
for:

- [Create plugins](https://code.claude.com/docs/en/plugins/create): plugin structure incl. `bin/` and
  plugin `settings.json`, namespaces, testing, and migration.
- [Plugin manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference): component schemas,
  `userConfig`, experimental components, persistent data.
- [Plugin loading reference](https://code.claude.com/docs/en/plugins/loading): version management and cache isolation.
- [Skills](https://code.claude.com/docs/en/skills): frontmatter reference, skill lifecycle, command-name
  derivation, and the plugin skill namespace.
- [Hooks reference](https://code.claude.com/docs/en/hooks): exec form vs shell form, event list,
  `Setup` event, skill-scoped hooks.
- [Plugin dependencies](https://code.claude.com/docs/en/plugins/dependencies): the `dependencies`
  array, automatic installation, version constraints, release tags, bundles.
- [Claude Code settings](https://code.claude.com/docs/en/settings): settings scopes and precedence.
- [Settings reference: `pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs):
  its storage and read scopes.
- `melodic-software/standards` `standards/engineering/shareable-artifact-design.md`: the
  artifact-agnostic consumer-facing design doctrine the design boundary, configuration ownership,
  and setup contract above specialize for plugins.
- `melodic-software/standards` engineering philosophy and cross-platform review criteria: repository
  design and verification policy.
- [Skill authoring best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices):
  naming-convention guidance this document deviates from deliberately.
- [Agent Skills specification](https://agentskills.io/specification): `name` field constraints and
  directory matching.
