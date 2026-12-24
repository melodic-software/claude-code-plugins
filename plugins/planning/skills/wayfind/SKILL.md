---
description: "Chart a large, foggy effort as a map of decision items on the tracker and work its frontier one decision at a time toward a PRD or work items. Use when an effort outgrew one session: 'turn this into a map', 'map this out', 'plan-the-plan'. Not for new efforts (/planning:interview) or sharp tickets (/work-items:decompose)."
argument-hint: "[chart|work|<item link>] [topic|map] [item]"
user-invocable: true
disable-model-invocation: false
shell: bash
metadata:
  workflow-stage: interview
  summary: Chart a too-big, foggy effort as a map of decision items worked one decision at a time
---

# Wayfind

**Arguments.** `[chart|work|<item link>] [topic|map] [item]`. e.g., /planning:wayfind chart `<topic>`, /planning:wayfind work, /planning:wayfind work `<map>` `<item>`, /planning:wayfind `<item link>`

## Pre-computed context

Labels: resolve them first, once per session, with `/work-items:track wayfind-labels` (if enabled), invoked via
the Skill tool; the tracker owns where its binding lives and how it is read. `<prefix>` is the
`prefix` it prints, default `wayfind:`; `<human-gated>` is its `human_gated`, default `needs-human`.
Its `REFUSED:` reply is a stop: report it, never take the defaults. So is a reply that shows the
action table or calls the action unknown: that work-items release predates the action, so ask for
the plugin to be updated. Every wayfind label is `<prefix>`, a space, then
its kind (`<prefix> map`, `<prefix> research`), and every label this skill writes or queries uses
those two values. Report both in one line, each with `(default)` or `(binding)`.

Open maps: list them at the start of every action with
`/work-items:track list --label '<prefix> map' --state open` (if enabled), invoked via the Skill tool
([`context/tracker-mechanics.md`](context/tracker-mechanics.md)). Without the `work-items` plugin,
wayfind cannot reach the tracker: say so and stop.

## Variables

Arguments: `$ARGUMENTS`

## Purpose

For an effort **too big to hold at once and too foggy to ticket**, where half the questions cannot
yet be phrased: turn it into a shared **map** on the work-item tracker whose children are
**decision items**, then work the map's frontier one decision at a time until its destination can
be handed onward. Say "map" and "decision item"; never "decision map". It is the escalation from an
interview that outgrew one session. The interview stays the entry for a brand-new effort
(`/planning:interview`), and may offer wayfind in its first round when the request already shows a
big, foggy effort.

**Plan, don't do.** A map holds *decisions*, not build work. Each resolved decision either sharpens
the map or feeds the destination. Nothing overrides this: no Notes line, standing preference or
item body carries execution into the map. The map lives as native tracker primitives, each
decision routes to a first-party skill, and execution artifacts live in the memory slice
`<memory_dir>/<slug>/` (default `.work/`; see
[`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md))
or, when more than one session reads them, as native issue artifacts on the owning item
("Shared files" below), never in the map.

**Opt-in escalation, not the default loop.** Sharp items that need no human skip planning maps
altogether, and bounded ambiguous efforts default to `/planning:interview`, parallel cloud
`explore` and `research` writing native issue artifacts, and `/work-items:decompose` (if enabled).
Use Wayfinder only when an effort genuinely outgrows one session and stays too foggy to ticket.

**Scope the map to one bounded destination** (one epic-sized outcome, never a whole product), and
chart a prototype item early wherever a cheap artifact would expose a look-or-behave question
before later decisions depend on it.

**Fidelity** is how concrete an artifact is: words and discussion, sketches or breadboards,
wireframes, prototypes, working code. Settle each decision item with the cheapest artifact that
answers its question, never below the level where it answers nothing; a prototype can cost less
than the discussion it replaces, so the cheapest answering artifact is not always the lowest. That
artifact sets the item's type (work step 5's table).

## Flow

- **Interview is the entry.** `/planning:interview` suggests wayfind once an interview passes its
  size threshold; that skill owns the threshold. An effort that fits one session skips the map.
- **Chart reads an existing interview ledger** and seeds the map from it (chart step 1). With no
  interview of the effort behind it (and none the user says was run), and only when the no-fog bail-out has not fired, chart offers the
  interview first, preloaded with what the user has already said, and runs it inline.
- **The map closes to `/planning:prd`, `/planning:plan` then `/work-items:decompose` (if enabled), or
  `/work-items:work` (if enabled)**, or ends in
  a decision record or a general summary when that is its destination (work step 8).

## Settings

Two settings, each resolved lowest layer first: the default, then the key in the repository's
`docs/conventions/planning.yaml`, read from this checkout (all keys and layers:
[`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md); schema:
[`${CLAUDE_PLUGIN_ROOT}/schemas/planning.schema.json`](${CLAUDE_PLUGIN_ROOT}/schemas/planning.schema.json)).
A missing file or key means the default. An invalid value is named with its file, key and value,
and the default applies. Report one line per setting naming its value and layer, e.g.
`wayfind_hitl_concurrency: 1 (default)`.

| Key | Default | Meaning |
|---|---|---|
| `wayfind_research_start` | `auto` | `auto`: start a research item without asking when research is the next step whatever the user picks (the frontier holds no item other than research items); otherwise ask first in an interactive session. `confirm`: always ask first in an interactive session |
| `wayfind_hitl_concurrency` | `1` | One human-in-the-loop item at a time per person: the most `<human-gated>` items of one map that one person (the assignee a claim sets) may hold at once, across all of that person's sessions. Research items never count against it |

An unattended (CI) session asks no one, so labels start research there: it starts a
research item only when the item carries `<prefix> research` and no `<human-gated>`, labels chart
set while a human was present. Adding or removing those labels is how a person starts or holds one.

## The fog test (the one call that governs everything)

For every uncertainty, ask: **can I phrase it as a sharp question?**

- **Sharp** (you can state the question, even if you can't answer it yet, even if it's blocked) →
  a **decision item** on the map (a typed sub-issue).
- **Foggy** (you can't yet put words to what's uncertain) → one **labeled bullet** in the map's
  *Not-yet-specified* section, until working the map makes it sharp enough to phrase.

Sharpness, not blockedness, is the line: a blocked-but-phrasable question is a ticket; an
unblocked-but-unphrasable worry is fog.

"I don't know" is a full answer, from the user or from you. Sort each unknown by who can settle
it: evidence can → a `research` item, researched before anyone recommends an answer; only the
user can → an `interview` item; nobody can phrase it yet → fog.

## Readiness: one engine, human only for intent and vision

Mode is the `<human-gated>` label, the human-gated role label every `/work-items` skill reads, which
keeps an item off every autonomous frontier
([`context/tracker-mechanics.md`](context/tracker-mechanics.md) "Check labels"). Wayfind applies it
more narrowly than the label's general meaning: only when resolving the item needs the user's
**intent or vision**: what they want, why, or which outcome they would accept. Any other item, whatever its type, is agent-capable. Wayfind has no readiness
rules or picker of its own: the work step picks by the order below and nothing else, and map items
stay out of `/work-items:work` (if enabled), whose frontier leaves out every item carrying a label that starts with `<prefix>`.

## Shared files

A map's shared work files (research findings, prototype notes, HTML mockups, drafts that later
sessions read) are published as **native issue artifacts** on the owning decision item via
`/work-items:track artifact` (if enabled), invoked via the Skill tool (wrapping `put-artifact`,
`list-artifacts`, and `get-artifact` on GitHub Issue Artifacts). Markdown documents use
`--type generic` (`--type plan` for plans) and `.html` mockups use `--type embedded_html`. Never
create ephemeral git branches for shared findings or prototypes. When the bound tracker adapter
reports issue artifacts unavailable (exit `6`), or a `work-items` release predates the `artifact`
action, degrade cleanly to the item's resolution comment. A file only one session reads stays in the
memory slice.

## Refer by name, link by URL

In everything the human reads, name each item by **title**. In a chat report (chart report, work
frontier) the number may follow as a suffix; never a wall of bare `#42, #43, #44`.

Every link written to the tracker (map body, item body, comment) is the item's title linked to its
absolute URL, never a bare `#<n>`, so it resolves from any page that quotes it. Cross-references between items use real ids only, written once those
ids exist (chart step 4); a placeholder number links to an unrelated issue.

## Editing the map body

Every edit to the map body, in either mode, applies its change to a copy of the body read right
before the write, then reads the body back: if the change is missing (another session wrote in
between), apply it to that copy and write again.

## Action Router

Parse the first token of `$ARGUMENTS`.

| Argument | Action | When |
|----------|--------|------|
| *(empty)* | **auto** | Open map exists → list its frontier by title, recommend one item and wait for the user's pick (several open maps: name them and ask which); an unattended session goes straight to `work`. No open map → propose `chart` and wait for the user's yes |
| `chart [topic]` | **Chart** | Build or extend a map, with no proposal to chart first; step 2's yes still comes before anything is created. **Interactive only**. Refuses non-interactive sessions (charting burns assumptions that need a human) |
| `work [map] [item]` | **Work** | Work one frontier item: the named one, else the first in creation order |
| An item reference (URL, `#<n>` or tracker key) | **Work** | Work that item on its map. A reference to a map itself (it carries `<prefix> map`) is handled as *(empty)* for that map |
| Any other text | **auto** | The text is the topic: an open map for it → as *(empty)*. Else propose `chart` with the topic and wait for the user's yes |

## Chart mode

Read [context/chart-mode.md](context/chart-mode.md) before the first charting step.

## Work mode

Read [context/work-mode.md](context/work-mode.md) before step 1.

## Escalation. Pull the user back to charting at choke points

`/planning:wayfind`'s description carries the proactive trigger. The sibling skills carry
**pull-back lines**: when `/planning:interview`, `/planning:plan`, or `/implementation:implement` (if enabled)
hits a task that is clearly too-big-and-foggy for their stage, they name `/planning:wayfind` as the escalation, **guiding the
user, never auto-switching**. Their pull-back wording lives in each of those skills; this skill
owns the trigger's meaning (too-big + fog, both, not either alone).

## Composition

| When | Skill | How it composes |
|---|---|---|
| Effort too big and foggy to ticket | **`/planning:wayfind`** (this) | Produces a map of decision items; closes to its destination |
| The entry, and a single sharp contract to lock | `/planning:interview` | Suggests wayfind past its size threshold; chart runs it inline when no interview exists and the no-fog bail-out has not fired; `interview`-typed items route here |
| Product intent still fuzzy | `/planning:prd` | Closure target when the destination is a PRD |
| Sharp build work | `/planning:plan`, `/work-items:decompose` (if enabled), `/work-items:work` (if enabled) | Closure targets for a set of build items (plan, then decompose) or one change |
| Human-only setup in a task item | `/wizard:generate` (if enabled) | `task`-typed items whose work only a human can do route here |
| Design-space item | `/planning:design`, `/event-storming:*` | `design`-typed items route here |
| Feasibility / UX unknown | `/prototype:pressure-test` (if enabled), `/prototype:explore-directions` (if enabled) | `prototype`-typed items route here (otherwise `/planning:design`) |
| External-evidence item | `/discovery:research` (if enabled) | `research`-typed items route here |

Pre-implementation order (blindspot → brainstorm/prototype → interview, calling a PRD when product
intent is unsettled and escalating here when it outgrows one session → reference port → design → plan → decompose): the workflow section of
`docs/finding-your-unknowns.md` in the marketplace repository.

## What this skill does not do

- **Does not do build work.** Build items live on the ordinary tracker (`/work-items:track add` (if enabled))
  after the map closes; a decision that resolves into buildable work is a graduation, not a map
  item. No Notes line overrides this.
- **Does not resolve a HITL item for the human** (inviolable). Non-interactive frontier filters
  `<human-gated>` items out.
- **Does not chart non-interactively.** The `chart` action refuses non-interactive sessions.
- **Does not build a map to justify its invocation.** No fog, or fits one session → route out
  (chart step 1's bail-out).
- **Does not store coordination in the memory tier or inside issue artifacts.** The map lives on
  the tracker; the memory slice holds checkout-local scratch only and issue artifacts hold published
  findings and mockups only.
- **Does not invent a second claim, mode or picking mechanism.** Claims use the `work-items`
  plugin's claim model (`/work-items:track start` (if enabled)); mode is the `<human-gated>` label; the pick is
  the named item or creation order.

## Next

- The map is charted: /planning:wayfind work.
- The map closed on a PRD: /planning:plan.
- The map closed on a plan of build items: /work-items:decompose.
- A prototype confirmed a provisional decision: /architecture:adr.

## Related

- Map closed on a decision record: /architecture:adr.

## Reference

- [`context/tracker-mechanics.md`](context/tracker-mechanics.md). The `/work-items:track` (if enabled) actions
  for map creation, typed-item creation, edges, frontier query, and the claim protocol
- [`context/map-anatomy.md`](context/map-anatomy.md). The map body template, the five sections,
  and the graduation/closure invariants
