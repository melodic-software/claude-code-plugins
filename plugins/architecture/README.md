# architecture

A Claude Code plugin that scans an existing codebase for **module-level
architecture friction** and proposes concrete improvements. It is proactive
discovery, distinct from reviewing a diff or planning new work: it hunts for
shallow modules, seam leaks, and locality gaps in code that already exists. A
companion skill, `adr`, records, audits and prunes architecture decision records in
whatever ADR convention the repository already has.

The first (and default) lens implements John Ousterhout's **deep-module**
concept from *A Philosophy of Software Design*. A module is *shallow* when its
interface is nearly as complex as its implementation, and *deep* when a small
interface hides large behavior. Deepening shallow modules improves both
testability and AI/agent-navigability: a small interface lets a reader grasp a
module's purpose without traversing the whole import graph.

`/architecture:principles` defines the module-design terms the findings use
(module, interface, implementation, seam, adapter, depth, leverage, locality)
and the checks built on them, with the source of each. Other skills load it by
name.

## What it does

1. **Explore for friction.** Walks the codebase (via a read-only exploration
   subagent), reads the project's glossary and architecture decision records if
   present, and applies the *deletion test* to anything suspected shallow.
   Would deleting it concentrate complexity, or merely move it?
2. **Present candidates.** Writes one HTML report to the OS temp directory, on the
   marketplace's shared page chrome (light and dark from the system setting, with a
   toggle). Tailwind and Mermaid load from a CDN at exact versions; without the
   network the page still reads. The header gives the evidence counts the
   verification gate reproduced, and each candidate has a card with a before/after
   diagram, a recommendation badge, and a dependency-category badge. Alongside it, writes a durable machine-readable
   candidate list that survives the session.
3. **Interview the selected candidate.** Once you pick one, walks the decision tree
   covering constraints, dependencies, the shape of the deepened module, what sits
   behind the seam, and which tests survive, then records the agreed shape for a
   planning step to consume. When you want alternatives, a *Design-It-Twice*
   branch frames the problem space, fans out parallel subagents that each design
   the interface under a deliberately different constraint, compares the results
   on depth, locality, and seam placement, and closes with an opinionated
   recommendation.

A second lens, `boundaries`, checks the module boundaries your repository has
already written down (in `REVIEW.md`, `ARCHITECTURE.md`, ADRs, rules files, an
existing architecture test, or the `## Boundary rules` section of your
architecture topic doc) against the project references
`/architecture:map-dependencies` reads from your build manifests. It lists each
reference that crosses a recorded rule, and each rule you confirm goes to a
findings file that `/corrections:codify findings` turns into an architecture-test
proposal. With no rule recorded, it shows the references and asks which
directions are forbidden; it never infers a rule from folder names.

The `conventions` lens reads the code and its history for the conventions
it already follows: its building blocks, the owner of each piece of state, and
the blueprint a new feature follows. It proposes each one as a rule and records
nothing until you say yes. An accepted boundary rule goes into the
`## Boundary rules` section of your architecture topic doc, where the
`boundaries` lens reads it. A place that departs from a convention goes to
`/corrections:codify`, and a paved-path entry goes to
`/discipline:reuse-or-replace`, which asks before it writes.

The three lenses and `improve-layout` below take their shared steps (base
freshness, scope, the convention home, memory-tier writes, badge bands, the
hand-off) the same way, from one plugin reference,
`reference/improvement-steps.md`.

A separate skill, `/architecture:improve-layout`, checks whether the files that
change together live together. A tested script reads your git history once and
finds the files that keep changing in the same commits, using code-maat's
coupling filters. It groups them into clusters and measures how far each cluster
spreads over folders. Each cluster becomes a card, judged against the layout
style your repository has written down. Pick one and the skill interviews you on
the target layout, then hands it to planning. It never moves a file. Its
settings are the `layout` object in `architecture.yaml`.

## Across repositories

A second lens works one altitude up, over a *set* of repositories rather than
inside one codebase. Run `/architecture:map-landscape` with no arguments and it
charts the repository you are in plus every repository its tracked files name,
one hop out. Your workflows, marketplace sources, module paths, and docs already
say which systems you build against; the skill reads them rather than requiring
every neighbor to be checked out beside you.

Two tested scripts do the collecting. `portfolio-facts.sh` derives owner,
runtime, target framework, dependencies, tooling, and last touched, each with the
file it came from. `reference-edges.sh` extracts typed, counted edges, and each
type trusts exactly one syntax: a workflow `uses:` step, a marketplace source, a
module path, or a plain citation. Anything no probe could derive stays `unknown`
rather than becoming a plausible guess, and a repository nobody names produces no
edge.

A landscape that draws at most two systems or no edges is reported as thin, with
the reason and what to run instead: `/architecture:map-components` when the
question is the modules inside one deployable, `/architecture:improve` for
module-design friction, or `/discovery:explore` for how the code behaves.

The answer is committed, not just printed. `landscape.json` holds the facts and
edges; `landscape.md` (mermaid `C4Context`) or `landscape.dsl` (Structurizr
`systemLandscape`) and `portfolio.md` are rendered from it, so two runs on the
same facts produce byte-identical files. A later run compares before it writes
and reports what moved: systems added or removed, edges gained or lost, facts
changed, evidence files gone. `--check` runs that comparison, writes nothing, and
exits non-zero, which is the shape a CI lane wants.

Scope is overridable. `--repos` charts exactly the repositories you list.
`--root` discovers, delegating to the `repo-fleet-hygiene` plugin when it is
installed and falling back to an announced bundled walk when it is not. `--out`
redirects one run's output without touching your declared home. The working
directory is never walked for nested repositories under any of them.

Nothing reaches the network unless you pass `--remote`, which fills facts for
referenced repositories that are not checked out here. An archived one is
charted and marked rather than dropped, because a landscape that hides archived
repositories hides exactly the dependencies worth acting on. A repository
outside your own owner is read-only reference in every mode: it is drawn and
recorded, never written to, and having a clone of it on disk does not move it
inside your enterprise boundary.

## Below the landscape

Each rung is its own skill. Facts come from a tested script. An edge cites the
file and the matched text. Anything no probe derives stays `unknown`.

`/architecture:map-dependencies` cites which project references which from build
declarations. The ecosystems it reads, and the ones it declines, are listed in its
`SKILL.md`. The record is `dependency-graph.json`. The human file is a mermaid flowchart. It
reads no dialect key.

`/architecture:map-components` draws the C4 component view of one deployable from
that graph. When `dependency-graph.json` is already present it renders that file.
Otherwise it runs `dependency-graph.sh`. The picture is `diagram_dialect.system`.

`/architecture:map-events` charts who publishes which message and who consumes it.
The shipped adapter is C# in the MassTransit shape. Orphan publishers and
consumers are findings. The picture is a mermaid flowchart and reads no dialect
key.

`/architecture:map-flow` traces one C# route, `Type.Method` or method name. Every
hop cites a tracked call site, and a call is followed only through its receiver's
declared type. An interface, service locator, reflection, or outside-the-tree call
stays unresolved. The picture is a mermaid sequence diagram and reads no dialect key.

`/architecture:map-containers` charts the deployables in one repository and the
stores they bind. Kind comes from the project output, a host builder, a
Dockerfile, or a process manifest. A directory name does not decide it.
Credentials are stripped before the record is written. The picture is
`diagram_dialect.system`.

`/architecture:map-context` draws one focal system, the people an operator stated,
and the external systems named by tracked configuration. Credentials never land
in the artifact. Actors are not derived from names in the repository. The picture
is `diagram_dialect.system`.

`/architecture:map-data` draws an entity-relationship diagram from tracked schema
declarations and does not open a database connection. The dialect is
`diagram_dialect.data` (`mermaid` or `dbml`, default `mermaid`). `--live` is
refused.

`/architecture:map-deployment` draws a C4 deployment view from tracked Docker
Compose, Kubernetes manifests, Terraform, Bicep, ARM templates, CloudFormation, and
Pulumi YAML programs, one diagram per environment. `--diff` lists declared
differences. Every emitted value passes the shared connection redactor. The
picture is `diagram_dialect.system`. Pulumi projects of any other runtime, Helm
(including a Terraform `helm_release`), and Kustomize are named and then the run
stops. Resources a reader parses and does not map are listed, and a read that
places no container is refused. `--live` is refused.

## Interactive views

Each `map-*` skill offers an interactive view of its JSON record after the report: a filter that
traces an id through every row naming it, and rows that open to their fields and citations. The markdown
and the record stay authoritative. The page is a checked-in template plus the record as escaped data, so
repository text never becomes markup or script. Where it is delivered, and where the `improve` deepening
report goes, comes from the shared medium resolver, which reads the plugin's `medium` option and the
`rendered-views` files in `docs/conventions` (a local file when none sets it). The procedure is in
`reference/rendered-view.md`.

## Record a decision

`/architecture:adr` discovers the ADR convention the repository
already uses (the directory, the numbering scheme, and the record shape) and
writes one record that follows it, reporting what it found before it writes.
Where nothing is declared and nothing exists, it names the rungs it searched,
recommends its short default template (title, context, decision and why,
considered options, optional consequences) beside one or two other shapes, and
writes nothing at all until you pick one: this plugin never imposes a convention
on a repository that has none. When a new decision replaces an existing record,
in whole or in part, one new record states the whole decision and the old one is
retired after your yes: deleted (the default), marked superseded, or archived,
per `adr_retirement`. The same change repoints or drops each line that cites the
old record, listed by `file:line`, and moves a reason found nowhere else to a
live file; citations in your other repositories are listed for changes there. A
decision that stands but whose text is stale is rewritten in place. After writing a
record it offers one pointer comment at the code the decision governs, added
only on your yes. `audit` lists records the code or a later decision no longer
backs, those already marked superseded, and those whose text is stale, with the
lines citing each, and changes nothing; `prune` retires or rewrites the ones you
accept, one group at a time. A team can set its own template,
extra admission triggers and retirement mode in `architecture.yaml`
(`reference/config.md`, "Decision-record keys"). The
upstream template catalog is cited by URL for you to read, under its own
CC BY-NC-SA 4.0 license; no template prose is copied into this plugin or into
your records.

## Enforce a boundary rule

`/architecture:enforce-boundaries` turns each rule in the `## Boundary rules`
section of your architecture topic doc into a check that runs where your
other checks run. It ships no tool or config: it looks for what the
repository already has and takes the strongest mechanism that can express the
rule, a boundary the build already enforces first, then your existing
architecture-test tool, then a tool researched at run time, and last a check
in your own convention. Each rule is proven on its own: an injected violation
must fail the check naming that rule, and the check must pass again once only
those lines are removed. The check is wired into the command that already runs
your checks, anything left for you (a CI step, a hook) is reported as not
wired, and each rule's entry gains the command that enforces it. Every write
waits for your yes, a new dependency always asks, and an unattended run stops
at the plan. With no rule recorded it writes nothing and points at the
`conventions` and `boundaries` lenses.

## Invoke

```shell
/architecture:improve            # defaults to the deepening lens
/architecture:improve deepening  # explicit
/architecture:improve deepening --unattended # no questions; writes a candidate file for the caller
/architecture:improve boundaries # recorded boundary rules against manifest edges
/architecture:improve conventions # derive conventions and propose rules
/architecture:improve-layout     # do files that change together live together?
/architecture:principles seam    # define a module-design term
/architecture:adr                # record one decision into the repo's convention
/architecture:adr audit          # list ADRs the code no longer backs
/architecture:adr prune          # retire the ADRs you accept from the audit
/architecture:enforce-boundaries # set up and prove a check per recorded boundary rule

/architecture:map-landscape --repos /path/to/a,/path/to/b
/architecture:map-landscape --root /path/to/code-root
/architecture:map-dependencies
/architecture:map-components
/architecture:map-events
/architecture:map-flow <entry>
/architecture:map-containers
/architecture:map-context
/architecture:map-data
/architecture:map-deployment --diff staging prod

/architecture:setup check        # read-only: report the declaration state
/architecture:setup apply architecture_dir=docs/architecture
```

Trigger phrases (Claude may also invoke it automatically): "improve
architecture", "find deepening opportunities", "shallow modules", "architecture
scan", "make this more testable", "module seams", "locality", "check our layer boundaries", "derive our
conventions", "do files that change together live together", "co-change layout",
"map our
landscape", "system landscape", "what systems do we have", "application
portfolio", "who owns which repo", "map
dependencies", "component diagram", "map events", "trace this route", "map
containers", "system context", "entity relationship", "deployment diagram".

## Consumer configuration

Every `map-*` skill reads `architecture_dir` (repo-relative, no default) from a
topic doc at your repository's convention home, `<home>/architecture/README.md`.
`landscape_dialect` (`structurizr` or `mermaid`, default `mermaid`) is the
landscape picture alone. The components, context, containers, and deployment
views read `diagram_dialect.system` (`likec4` or `c4-plantuml`, no default: unset
draws no C4 view) and `map-data` reads `diagram_dialect.data`, both from the
authoring-formats topic doc. Flow, events, and dependencies are mermaid
and read no dialect key.
Optional `component_layers` is the outside-to-inside list
`/architecture:map-components --group-by layer` reads. The contract, including
which skill reads which key, lives in [`reference/config.md`](reference/config.md).
`/architecture:setup` owns the declaration: `check` reports the state read-only,
`apply` converges the pointer region and the topic doc. With no
`architecture_dir` declared and none confirmed, the map skills stop and point
at setup rather than choosing a directory for you.

## Persistence

The durable candidate list lands in the memory tier:
`<memory_dir>/<topic-slug>/deepening-candidates-<timestamp>.md`, default
`.work/<topic-slug>/`. That path is never committed (the memory root
self-ignores), so scan output cannot leak into your git history. A working-docs
root your repo declares in `CLAUDE.md` or `.claude/rules` replaces `.work/`; the
skill reports the path either way.

## Configuration

The plugin options are listed under Options reference below. Beyond them, the
plugin adapts to your project through your project's own context: its glossary
(if any), its architecture decision records, and its work-artifact convention.
The map keys are consumer-side, not plugin-side; see Consumer configuration
above.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install architecture@melodic-software
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `medium` | string | `"auto"` | Where the map-* views and the improve report go. auto (default): a local file; terminal: no page; file: a local file; artifact: a private Artifact (the improve report stays a local file); hosted is read as artifact. A team rendered-views file never publishes. |
| `adr_template` | string | *(none)* | Absolute or ~/ path to your own ADR template, used by /architecture:adr when a repository has no ADR convention. Empty: the bundled template. A repository's team or personal architecture.yaml overrides it, and a repository's own ADR convention always wins. |
| `adr_retirement` | string | `"delete"` | How /architecture:adr retires a record its life cycle says to retire, after your yes. delete (default): remove the file; its number is never reused. supersede: mark it superseded. archive: move it to the ADR folder's archive folder. A repository's team or personal architecture.yaml overrides it. |
| `branding` | string | *(none)* | Palette, type and logo overrides for rendered HTML pages as one JSON object matching branding in docs/conventions/rendered-views.yaml. Empty (default): shipped look. Repository team and personal override files win; invalid values are reported and ignored. |

### How to set these

Set the options above for `architecture@<marketplace>`, replacing `<marketplace>` with the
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

## License

MIT (SPDX-License-Identifier: MIT).
