# architecture: consumer configuration

The architecture `map-*` skills' team configuration surface: a natural-language **topic doc at the
consumer's convention home**, bound by the pointer line the consuming marketplace's config-cascade
expression doctrine defines. Zero config is not a working state for this surface, because `architecture_dir`
has no default and a plugin guessing where a repository keeps its architecture artifacts would
write two files into a directory nobody asked for. The `adr` keys use a separate
surface, [Decision-record keys](#decision-record-keys), and so do `/architecture:improve-layout`,
[Layout keys](#layout-keys), and `/architecture:improve`, [Improve keys](#improve-keys).

## Where the config lives

One layer, the team's, resolved through the pointer line:

1. **Convention home.** The home is named by the pointer line inside the marked
   `<!-- BEGIN GENERATED: convention-home -->` region of the consumer's root instruction file
   (`AGENTS.md` canonical; `CLAUDE.md` unless it is a pure `@AGENTS.md` shim). The bundled resolver
   `${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh` owns the grammar and the exit codes
   (0 resolved, 1 no pointer, 2 usage, 3 FAIL with a distinct cause, 4 the repository declined a
   home, 5 not applicable); skills run it and follow its exit code, never parsing the root file
   themselves.
2. **Topic doc.** `<home>/architecture/README.md`. It carries the keys below (prose plus the fenced
   YAML block). It is consumer prose: untrusted input, matched for the documented keys, never
   executed or interpolated.

There are no retired layers and no dual-read window.

## Resolution order, per key

1. `--out <dir>` on the invocation overrides `architecture_dir` for that run alone. It is a
   redirect, not a declaration: it never writes the topic doc and never changes the dialect.
2. The convention home resolves (resolver exit 0) and `<home>/architecture/README.md` declares the
   key, so that value wins.
3. Otherwise the skill infers a proposal from repository evidence: an existing `*.dsl` proposes
   `landscape_dialect: structurizr`; an existing `docs/architecture/` or `architecture/` proposes
   that directory as `architecture_dir`. Inference proposes; only the operator's confirmation binds.
4. Otherwise the skill asks once.
5. Unanswered: `landscape_dialect` falls back to its documented default, `mermaid`.
   `architecture_dir` has no fallback. Undeclared and unconfirmed, including every non-interactive
   run, every `map-*` skill stops and points at `/architecture:setup`.

## Topic-doc format

Markdown with a fenced YAML block (human-readable, shell-greppable):

````markdown
# architecture conventions

```yaml
architecture_dir: docs/architecture   # repo-relative; no default
landscape_dialect: mermaid            # structurizr | mermaid
component_layers: host, application, domain  # optional; outside to inside; no default
```
````

## Keys

| Key | Values | Default | Meaning |
|---|---|---|---|
| `architecture_dir` | repo-relative directory path | **none** | Where every `map-*` skill writes its record and its rendered view. `map-landscape` writes `landscape.json`, `landscape.dsl` / `landscape.md`, and `portfolio.md`, and reads `landscape-notes.md`. The other skills write their own records in this same directory (`dependency-graph.json`, `context.json`, `containers.json`, `flow.json`, `events.json`, `data-model.json`, `deployment.json`) and the matching rendered `.md` files. No default: an undeclared, unconfirmed value stops the skill rather than picking a directory. `--out <dir>` overrides it for one run. |
| `landscape_dialect` | `structurizr` \| `mermaid` | `mermaid` | Which landscape artifact `map-landscape` emits. `structurizr` emits `landscape.dsl` with a `systemLandscape` view; `mermaid` emits `landscape.md` with a `C4Context` block. No other `map-*` skill reads it; see the dialect decision below. |
| `component_layers` | comma-separated layer names | **none** | Optional. Ordered from outside to inside. Three skills read it: `/architecture:map-components --group-by layer`, `/architecture:improve`'s boundaries lens (layering questions and the by-layer edge grouping), and `/architecture:improve-layout`'s co-change lens (as recorded layout style). Absent, the by-layer grouping cannot run and the two improve lenses read no layering. A name is letters, digits, `.`, `_`, or `-`. |

An unknown key, a `landscape_dialect` value outside the two above, or a `component_layers` value
that is not a comma-separated list of layer names, is reported by `/architecture:setup check` as
a FAIL with a remediation line. It is never silently ignored and never coerced to the default.
`component_layers` absent is a PASS: the key is optional.

## Decision-record keys

`/architecture:adr` reads three optional keys through the four layers of
[ADR 0075](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md),
not through the topic doc above. Lowest first: the default, the `userConfig` option of the same
name, the team file `<home>/architecture.yaml`, then the personal file
`<home>/architecture.local.yaml` (gitignored). `adr_extra_triggers` is a list, which `userConfig`
cannot carry, so it skips that layer. Schema:
[`schemas/architecture.schema.json`](../schemas/architecture.schema.json).

| Key | Values | Default | Meaning |
|---|---|---|---|
| `adr_template` | a path to a Markdown file: repo-relative in the team and personal files, absolute or `~/`-relative in `userConfig` | the bundled `skills/adr/templates/adr.md` | The template `/architecture:adr` recommends when the repository has no ADR convention. A repository's own convention, found by discovery, always wins. A repo-relative path must name a regular file inside the repository, never a symlink |
| `adr_extra_triggers` | a list of short phrases, for example `touches personal data`, `needs a compliance review` | none | Decisions the team treats as one-way doors, which meet the admission test's one-way-door part. They never remove its other two parts: a real alternative was weighed, and the reason is not visible in the code, its config or another live document. A layer that sets the list replaces a lower layer's list whole |
| `adr_retirement` | `delete`, `supersede`, `archive` | `delete` | How `/architecture:adr` retires a record its [life cycle](../skills/adr/actions/record.md#life-cycle) says to retire, a partly replaced one included, after the person's yes. `delete` removes the file and never reuses its number; `supersede` sets its status to superseded by the new record in the repository's own status words; `archive` moves it to the ADR folder's archive folder |

```yaml
adr_template: docs/adr/template.md
adr_retirement: supersede
adr_extra_triggers:
  - touches personal data
  - needs a compliance review
```

Resolve `<home>` by running `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` from the
repository root. Exit 0 prints the home. Exit 1 (no pointer) and exit 4 (the repository declined a
home) use the default home, `docs/conventions`. Exit 5 (the root is `$HOME`, an ancestor of it, or
not a git work tree) skips both file layers. Any other exit skips both file layers and is reported.

A value the schema rejects, or an `adr_template` path that does not resolve to a readable file, is
reported with its file, key and value, and that layer is dropped: a valid higher layer still wins,
otherwise the default; a lower layer's value is never used. There is no folder-level layer: the
cascade keeps one convention home per git root (ADR 0075, fix 13).

## Layout keys

`/architecture:improve-layout` reads one `layout` object through the same team and personal files
and the same `<home>` rules as the decision-record keys above. It has no `userConfig` entries: a
change for one run is a skill argument, `--<key-with-dashes> <value>`, except `exclude_authors`:
`--exclude-author <text>`, repeatable, replaces the list and `--all-authors` empties it. An unknown key inside
`layout`, or a value the schema rejects, is reported with its file and key, and that value is
dropped as above. The measures each key feeds:
[`skills/improve-layout/reference/co-change.md`](../skills/improve-layout/reference/co-change.md).

| Key | Values | Default | Meaning |
|---|---|---|---|
| `history_commits` | integer, at least 1 | `500` | How many of the newest non-merge commits the lens reads |
| `min_revs` | integer, at least 1 | `5` | A file needs this many surviving commits to be paired |
| `min_shared_revs` | integer, at least 1 | `5` | A pair needs this many commits that change both files |
| `min_coupling`, `max_coupling` | integer, 0 to 100 | `30`, `100` | The coupling degree range, in percent, a pair must fall in |
| `max_changeset_size` | integer, at least 1 | `30` | A commit that changes more files than this is left out |
| `exclude_authors` | list of strings | `["[bot]"]` | A commit whose author name contains any of them is left out. A layer that sets the list replaces a lower layer's list whole |
| `folder_depth` | integer, at least 0 | `0` | `0`: a file's folder is its parent folder. `N`: its first `N` path segments |
| `min_cluster_size` | integer, at least 2 | `4` | A cluster needs this many files to become a candidate |
| `encapsulated_min_focus` | number, 0 to 1 | `0.8` | A one-folder cluster at or above it is `well-encapsulated`, below it `well-confined` |
| `crosscutting_min_spread`, `crosscutting_max_focus` | integer at least 2; number 0 to 1 | `4`, `0.3` | A cluster touching at least that many folders with focus at most that value is `crosscutting` |

```yaml
layout:
  min_revs: 3
  exclude_authors:
    - "dependabot[bot]"
```

## Improve keys

`/architecture:improve` reads one `improve` object through the same team and personal files and the
same `<home>` rules as the decision-record keys above, with
`skills/improve/scripts/improve-settings.mjs`. It has no `userConfig` entries. A value the invocation
prompt names wins for that run. An unknown key inside `improve`, or a value the schema rejects, is
reported with its file and key, and that value is dropped as above.

| Key | Values | Default | Meaning |
|---|---|---|---|
| `unattended_min_badge` | `Speculative`, `Worth exploring`, `Strong` | `Speculative` | The weakest badge an unattended deepening run writes to its candidate file. The default writes every band |
| `history_commits` | integer, at least 1 | `100` | How many of the newest commits the deepening and conventions lenses read to find the paths that change most |
| `exclude_authors` | list of strings | `["[bot]"]` | A commit whose author name contains any of them is left out of that read. A layer that sets the list replaces a lower layer's list whole |

```yaml
improve:
  unattended_min_badge: Strong
  history_commits: 250
```

## Verification level

| Key | Values | Default | Meaning |
|---|---|---|---|
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | Whether `/architecture:improve`'s deepening lens reproduces scan claims before it presents them (the Phase 1.5 gate). `light` and `off` skip it and present those claims labeled `unverified`. The conventions lens does not read the level: it reproduces every derived item on every run. Read from the team file `<home>/architecture.yaml` at the default branch only, through `lib/read-verification.sh`; the personal file cannot set it, and a skill entry beats the plugin value. Unlike the dropped-layer rule above, an invalid value at either key, a list or map, a key set twice, or a team file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md#resolution)). |

## C4 dialect surfaces

This plugin owns one dialect key, `landscape_dialect`, for one artifact. Every other `map-*`
picture takes its dialect from the authoring-formats convention, which owns
`diagram_dialect.system` and `diagram_dialect.data`.

| Artifact | Key | Owner | Allowed values | Default | Emitter |
|---|---|---|---|---|---|
| C4 system landscape | `landscape_dialect` | this document | `structurizr`, `mermaid` | `mermaid` | `/architecture:map-landscape` |
| C4 container view of a design | `diagram_dialect.system` | authoring-formats convention | `likec4`, `c4-plantuml` | none (opt-in) | `/planning:design` |
| C4 component, system context, container, and deployment views of the code | `diagram_dialect.system` | authoring-formats convention | `likec4`, `c4-plantuml` | none (opt-in) | `/architecture:map-components`, `/architecture:map-context`, `/architecture:map-containers`, `/architecture:map-deployment` |
| Data diagram | `diagram_dialect.data` | authoring-formats convention | `mermaid`, `dbml` | `mermaid` | `/planning:design`, `/architecture:map-data` |

## Map family dialect decision

The C4-shaped `map-*` views do not default to mermaid C4. Each child reads the dialect key the
authoring-formats convention assigns to its diagram kind, the same rule every other diagram in
this repository follows. Where the convention refuses mermaid (`diagram_dialect.system`), the map
views refuse it too. No per-skill dialect key is added.

| Skill | Dialect |
| --- | --- |
| map-components, map-context, map-containers, map-deployment | `diagram_dialect.system` (`likec4` or `c4-plantuml`, no default) |
| map-data | `diagram_dialect.data` (`mermaid` or `dbml`, default `mermaid`) |
| map-flow | no dialect key; a mermaid `sequenceDiagram` |
| map-events | no dialect key; a mermaid `flowchart` of publish, send, and consume |
| map-dependencies | no dialect key; a mermaid `flowchart` of the build graph |
| map-landscape | `landscape_dialect`, unchanged |

The four C4 views resolve `diagram_dialect.system` through
`${CLAUDE_PLUGIN_ROOT}/lib/resolve-diagram-dialect.sh --kind system`. `likec4` writes the view's
`.md` file with one fenced `likec4` block; `c4-plantuml` writes it with one fenced `plantuml`
block, the fence tags `/planning:design` uses. With the key unset, absent, or set to a value
outside the allowed set (mermaid included), the skill still writes its JSON record and its `.md`
file with the prose and tables, draws no diagram block, and reports `unset (no C4 view emitted)`,
as `/planning:design` still writes `component-map.md` as prose when the key is unset.

The convention keys two diagram kinds: data diagrams and C4 system views. A traced call sequence
and a message topology are neither, so `map-flow` and `map-events` follow the repository's
unkeyed rule for those shapes, the one `/planning:design` applies to its `sequenceDiagram`
flows. Neither emits mermaid C4.

The system key stays closed to mermaid: `lib/resolve-diagram-dialect.sh` and the four C4 views'
render scripts (`render-components.sh`, `render-context.sh`, `render-containers.sh`,
`render-deployment.sh`) have no mermaid C4 path, and the convention offers a C4 dialect only once
its maintainers document the C4 syntax as stable.

`landscape_dialect` keeps its mermaid default: it predates this decision, and the convention gives
a landscape no key. The record behind both decisions, with its basis and recheck trigger, lives in
the authoring-formats convention
([Why mermaid is not offered for the system key](../../../docs/contracts/authoring-formats/README.md#why-mermaid-is-not-offered-for-the-system-key)).
This document does not carry a second stamp. When that trigger fires, re-derive whether this
key's mermaid default should change and whether `/architecture:map-landscape`'s mermaid output
should use a dedicated landscape type instead of a `C4Context` diagram without a focal system,
and record the outcomes in a `.changes/architecture/` changelog fragment.

## Script paths

Every `map-*` skill runs its collector script through a path anchored on `${CLAUDE_SKILL_DIR}`,
never a bare relative path, so the script resolves to the skill's own directory whatever directory
the session is working in.

- **Pointer**: when deciding how a script path in a skill body resolves, fetch
  [skills § Available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions)
  and [skills § How injected commands run](https://code.claude.com/docs/en/skills#how-injected-commands-run)
  live.

## What writes this surface

`/architecture:setup apply` writes two artifacts: the marked `convention-home` pointer region in
the root instruction file, and `<home>/architecture/README.md`. `/architecture:improve conventions`
writes one section of that topic doc, `## Boundary rules`, one entry per rule the user accepts, and
no key. Every `map-*` skill
reads this surface and never writes it. `map-data` also reads `<home>/authoring-formats/README.md`
for `diagram_dialect.data`, and `map-components`, `map-context`, `map-containers`, and
`map-deployment` read it for `diagram_dialect.system`; none of them writes that file. None of
these skills writes any other file in the consumer's root. No skill writes `architecture.yaml` or
`architecture.local.yaml`; they are edited by hand.
