# Context usage: reader contract (semantics, tuning, and consumers)

## Contents

- [Zone is not a compaction indicator](#zone-is-not-a-compaction-indicator)
- [Prompt cache](#prompt-cache)
- [Zones (machine-scope tuning, optional)](#zones-machine-scope-tuning-optional)
- [Session-id discovery (how a consumer learns its own id)](#session-id-discovery-how-a-consumer-learns-its-own-id)
- [Idle sessions](#idle-sessions)
- [Sessions with no writer (`unknown` is structural)](#sessions-with-no-writer-unknown-is-structural)
- [Invariants and boundaries](#invariants-and-boundaries)
- [Consumers](#consumers)

Companion to [reader-contract.md](reader-contract.md), which owns the reader interface, snapshot
file shape, fail-open capability detection, occupancy and combination rule, module behavior, and
evidence-degraded marker, as well as the recheck trigger governing dated records across both files.
This file covers compaction semantics and auto-compact tuning, prompt cache, `zones.json`,
session-id discovery, idle and writerless sessions, contract invariants, and consumers.

## Zone is not a compaction indicator

A compacted session's `used_percentage` **resets downward** while the evidence in its
conversational context is already gone. The zone then reports the room regained, not the evidence
lost, so a consumer that knows its session was compacted (or summarized by the harness) reads that
fact beside the zone, including a green `light` reading. The snapshot's figures cannot tell you
compaction happened; `evidence_degraded`, the marker, or the session itself can.

**The docs publish the default thresholds; we state no figure.** The default depends on the model,
the window it runs with, and the environment. This is a documentation pointer, not something read
at run time: the docs' default-thresholds section,
[Claude Code model config, "Default auto-compact thresholds"](https://code.claude.com/docs/en/model-config#default-auto-compact-thresholds).
`CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` implies a percentage default that no page publishes as a number. **Pointer:** when deciding what
that variable does, fetch
[Claude Code environment variables: variables](https://code.claude.com/docs/en/env-vars#variables)
live. The empirical
check (2026-07-24, execution session): no auto-compact event exists in the producing machine's
entire transcript history; the largest session ran to 308k total input tokens uncompacted on a
1M-class window. So the shipped bands keep the provenance stated under "Band provenance" in [reader-contract.md](reader-contract.md#occupancy-and-combination-rule),
with a declared margin: the heavy band leads the default trigger that table gives for the model in
use. The trigger is **model- and environment-dependent**, so no single band set is
correct everywhere. The module reads the live threshold rather than assuming one: wherever the
breakdown reports `autoCompactThreshold`, every token edge is held under it (see "Effective token
edges" in [reader-contract.md](reader-contract.md#occupancy-and-combination-rule)). `zones.json` remains the correction path if compaction is ever observed earlier where no
threshold is reported.

Two adjacent decisions. A gap between the statusline percentage and `/context` is never read as a
fault in either one. With auto-compact turned off, the heavy band is the *only* tripwire, so it
matters strictly more, never less.

- **Pointer**: for how the statusline percentage's timing compares with `/context`, see
  <https://code.claude.com/docs/en/statusline#troubleshooting>; for turning auto-compact off, see
  <https://code.claude.com/docs/en/settings-reference#autocompactenabled>.

### The trigger is operator-tunable

The docs publish the default thresholds (pointer above), and the point at which auto-compact fires
is a configured value the operator can set. The table lists the surfaces we hold a decision about,
not a closed set: the pointers hold the full set of surfaces, their units, ranges, forms, and
precedence.

| Surface | Kind | What this plugin relies on | Pointer |
|---|---|---|---|
| `autoCompactWindow` | settings key (top level or per model) | A token count that moves the trigger for the model it applies to. Unset, the default is the docs' default-thresholds section (pointer above). Set, the module reads the window the engine settled on, measures `used_percentage` against it and publishes it as `context_window.auto_compact_window` (below). Normalize it into the percentage shape before comparing (below). | [settings-reference: `autoCompactWindow`](https://code.claude.com/docs/en/settings-reference#autocompactwindow); [settings-reference: `modelSettings`](https://code.claude.com/docs/en/settings-reference#modelsettings); [model-config: Set the auto-compact window](https://code.claude.com/docs/en/model-config#set-the-auto-compact-window) |
| `autoCompactWindow` | subagent frontmatter | A subagent can carry its own window. The snapshot cannot see that window, and the surface is not probed, so we never assume a subagent shares the session's trigger. | [sub-agents: Subagent auto-compact window](https://code.claude.com/docs/en/sub-agents#subagent-auto-compact-window) |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW` | environment variable | Read as the effective window ahead of the setting, the command, and the flag, unless Claude Code ignores its value. | [env-vars: Variables](https://code.claude.com/docs/en/env-vars#variables); [model-config: values and warnings](https://code.claude.com/docs/en/model-config#claude_code_auto_compact_window-values) |
| `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` | environment variable | Read as able only to move the trigger earlier, never later. | [env-vars: Variables](https://code.claude.com/docs/en/env-vars#variables) |
| `autoCompactEnabled` / `DISABLE_AUTO_COMPACT` | `settings.json` key / environment variable | Either one turning auto-compact off leaves the heavy band as the only tripwire. `DISABLE_AUTO_COMPACT` leaves the manual `/compact` command available. | [settings-reference: `autoCompactEnabled`](https://code.claude.com/docs/en/settings-reference#autocompactenabled); [env-vars: Variables](https://code.claude.com/docs/en/env-vars#variables) |
| `DISABLE_COMPACT` | environment variable | A separate, broader switch the plugin does not read. The env-vars page documents it as: "Set to `1` to disable all compaction: both automatic compaction and the manual `/compact` command". It turns off manual `/compact` too, which `DISABLE_AUTO_COMPACT` does not. | [env-vars: Variables](https://code.claude.com/docs/en/env-vars#variables) |

We read a configured window above the model's context window as the model's window: it extends
nothing.

- **Pointer**: per row above.
- **As of**: 2026-10-15 for the `DISABLE_COMPACT` row, which quotes the page; none for the
  other rows, which are pointers.
- **Recheck trigger**: for the `DISABLE_COMPACT` row, a release note or one of those sections
  changes a surface's units, range, precedence, or the set of surfaces itself; none for the
  other rows.

**The module follows the effective window.** It never reads a configured window or resolves
precedence itself: it reads the window the engine settled on, the `rawMaxTokens` of
`$.session.usage({ breakdown })` (the `/context` breakdown), whose `autocompactSource` says
which surface set it (`env`, `settings`, the model's default, and the rest). It measures
`used_percentage` against that window and publishes it as `context_window.auto_compact_window`,
so the `zones.json` percentage edges, `thresholds` and approach margin apply to the auto-compact
window as written, with no rescaling. The token edges follow the same window through the clamp
under "Effective token edges" in [reader-contract.md](reader-contract.md#occupancy-and-combination-rule): a class cap stays a ceiling, and the edge in force is the lesser of
it and the band's percentage of that window, held under `auto_compact_threshold`. Without a
breakdown, or with a window above the model's, the percentage is of `context_window_size` and
`basis_source` is `fallback`. A probe on Claude Code
2.1.317 (2026-11-03, one `claude -p` turn on a 1000000-token model) read `rawMaxTokens` 400000 with
source `env` under `CLAUDE_CODE_AUTO_COMPACT_WINDOW=400000`, 300000 with source `settings` under a
top-level `autoCompactWindow`, and 250000 under a per-model `modelSettings` value, where a
`$.settings.read` of the top-level key returned nothing.

The shell reader (`scripts/context-zone.sh`) and its copies print the module's published `zone`
from a fresh snapshot, so under any window they report what the module resolved; they hold no
edges of their own.

- **Pointer**: when a decision depends on where the window is stored or which value wins for the
  active model, fetch
  <https://code.claude.com/docs/en/settings-reference#modelsettings> and
  <https://code.claude.com/docs/en/model-config#set-the-auto-compact-window> live; for the
  breakdown's fields (`rawMaxTokens`, `autoCompactThreshold`, `autocompactSource`,
  `isAutoCompactEnabled`), the per-build mod types (`SessionContextBreakdown`); for what the
  status line's percentage is of,
  [status line: context window fields](https://code.claude.com/docs/en/statusline#context-window-fields)
  and [changelog 2.1.336](https://code.claude.com/docs/en/changelog#2-1-336).

A dated observation, not the order of record (the pointers above hold that, and no decision here
depends on it): on Claude Code 2.1.296, in a throwaway config directory, `/autocompact` saved the
window at user settings `modelSettings.<model id>.autoCompactWindow`, and the effective window
followed, highest first, `CLAUDE_CODE_AUTO_COMPACT_WINDOW`, `--autocompact`, a project top-level
`autoCompactWindow`, the user per-model value, then the user top-level key. Managed settings follow
the docs, not this probe. The project-scope, flag and environment-variable rows, plus a project
per-model value outranking the project top-level key, are rerun as `/harness-ops:behavior-probes`
cases in its `autocompact` area, which passed on Claude Code 2.1.312 on 2026-10-28; the user-scope
rows have no case yet.

- **Pointer**: <https://code.claude.com/docs/en/model-config#set-the-auto-compact-window>,
  <https://code.claude.com/docs/en/settings-reference#modelsettings>, and
  <https://code.claude.com/docs/en/cli-reference#cli-flags> for `--autocompact`.
- **As of**: 2026-10-10
- **Recheck trigger**: a release note touches `/autocompact`, `--autocompact`, or `modelSettings`,
  or those sections publish an order that differs from this one.

**Normalize before comparing: the trigger is not in occupancy.** The two zone shapes answer
different questions and must never be equated (see [Occupancy and combination rule](reader-contract.md#occupancy-and-combination-rule)), and the
trigger belongs to the **percentage** shape's accounting, not the token shape's: `used_percentage`
is input-token-based and answers *distance to compaction*, while the token bands measure
**occupancy** (`total_input_tokens + total_output_tokens`) and answer *distance to quality loss*.
A configured window is a fill threshold, so the module compares it against the percentage shape.
It touches the token shape only as a bound: each token edge is clamped to `pct × basis` and kept
under `auto_compact_threshold`, so an occupancy edge is never published where compaction would
already have run, and `heavy` is reachable before compaction.

We read `used_percentage` as a share of the auto-compact window, and compaction runs a little
before that window's cap, so **we never read the percentage as a forecast of when compaction will
run**. Pointer: for the `CLAUDE_CODE_AUTO_COMPACT_WINDOW` row, see
<https://code.claude.com/docs/en/env-vars#variables>.

**Tune bands below the effective trigger, never above it.** Whatever the trigger resolves to on a
machine, the `heavy` band should be reached first. A zone reading exists so the session arrives at a
boundary decision while that decision is still being made deliberately, through the operator menu in
[reader-contract.md](reader-contract.md#the-module-first-shipped-consumer). If auto-compact fires first, the harness has already made a lossy choice
on the session's behalf and the boundary was reached too late. We read a firing diagnostically,
as **a missed boundary**, not as a sign that the window was managed. Lowering the window moves the
trigger, and the percentage moves with it, since it is measured against that window. Compaction
runs a little before the window's cap (for the per-model `auto` defaults, see
<https://code.claude.com/docs/en/model-config#default-auto-compact-thresholds>). When the threshold sits above the
`moderate` percentage edge, the percentage shape reaches `heavy` first; either way the token
edges follow: each is clamped to its band's percentage of the lowered window and kept one token
under `auto_compact_threshold`, so a class cap above the lowered window never leaves `heavy`
unreachable. Raising the window again restores the cap with no change anywhere. The module does
this arithmetic and publishes the result in `bands`; pulling `zones.json` edges down by hand for a
lowered window would count the window twice.
Pointer: for what a hook can do before an automatic compaction, see
<https://code.claude.com/docs/en/hooks#precompact>.

That diagnostic reading is adopted; the prescription that usually travels with it is not. **Leave
auto-compact enabled.** Disabling it is a defensible operator choice on an attended machine, but it
is not this plugin's guidance: unattended cloud and autonomous sessions have no human at the
boundary, and for them a degraded continuation beats a hard stall at the window. The shipped ladder
is instrumentation, not prohibition: observable zones and advisory injection, with auto-compact
remaining the last-resort safety net beneath both (recheck when Claude Code removes the
auto-compact setting or changes what it does at the window).

**On folklore numbers.** The auto-compact window figure in the vendored Boris playbook, §64, is a
widely-cited practitioner anchor. We record it as a **named anchor, never an adopted number**: its
calibration predates the 1M-window models these sessions run on, and we do not treat its
context-degradation premise as holding on them. A lowered window remains a legitimate cost and
compaction-timing choice on its own terms.

- **Pointer**: for the practitioner figure, see `/playbooks:boris` §64 ("Lower Your Auto-Compact
  Threshold"); for the current models' context windows, see
  [Latest models comparison](https://platform.claude.com/docs/en/about-claude/models/overview#latest-models-comparison).

## Prompt cache

The statusline payload's `prompt_cache` object carries the main conversation's cache state (warm
or cold, expiry, re-cache size, hit ratio, misses and the last miss's cause). A mod's
`$.session.usage()` carries part of it as `promptCache` (warm, expiry, TTL, re-cache size and the
last miss's causes; no hit ratio or miss counts) from Claude Code 2.1.333 on. The module neither
reads nor snapshots either: the snapshot carries `context_window` only. `plugins/context-usage/scripts/cache-line.mjs`
reads the object from a statusline JSON payload on stdin and prints one status-line segment, or
nothing when the object is absent. It prints whatever cause names `last_miss_cause.causes` carries,
with no fixed list of its own. The segment covers the main conversation only: the object leaves
out subagent and workflow requests, and a status line does not run in cloud or `-p` sessions
(see `reference/cloud-headless-capture.md`). Pointer: for the object, its fields and the
`expires_at` re-run, see <https://code.claude.com/docs/en/statusline#prompt-cache-fields> and
<https://code.claude.com/docs/en/statusline#last-miss-cause>; for what a mod receives, the
`SessionPromptCache` type the [mods reference](https://code.claude.com/docs/en/plugins/mods/reference)
points to, and [changelog 2.1.333](https://code.claude.com/docs/en/changelog#2-1-333). Recheck
trigger: `promptCache` gains the hit ratio and miss counts, at which point the band row can carry
this line instead.

## Zones (machine-scope tuning, optional)

`~/.claude/context-usage/zones.json` holds the operator's overrides only. The module lays it over
the shipped defaults in `hooks/zone-defaults.ts` key by key: a key the file does not set keeps its
default, so an absent file or `{}` means every default is in force, and a changed default reaches
every machine that did not override it. A present, valid `token_bands` replaces the whole class
table, not single rows. The module publishes the result in each snapshot's `bands`, which the
operator's status line and every consumer read, so what the human sees and what consumers decide
on never drift. Zones say *where you are*; consumers decide *what to do*.

An override example (not the defaults), moving only the percentage edges:

```json
{
  "light_max_used_percentage": 40,
  "moderate_max_used_percentage": 70
}
```

`token_bands`, when set, maps each decimal window-class string to an object with
`light_max_tokens` and `moderate_max_tokens`, the class caps; `hooks/zone-defaults.ts` shows the
shipped table in the same shape.

Validity is **per shape, independently**:

- **Percentage keys:** both values numeric, `0 < light_max < moderate_max ≤ 100`. Malformed
  (unparsable file, not an object, non-numeric, inverted, out of range, one key without the
  other, or both absent from an object holding a key outside `token_bands`, `actions`,
  `approach_margin`, `thresholds` and `staleness_seconds`) → shipped percentage defaults with a
  visible toast from the module. An object with neither key and only those five keys keeps the
  shipped percentage defaults silently. The two percentage keys are overridden together.
- **`token_bands` (optional):** when present, an object whose every key is a decimal window-class
  string and every value carries numeric `light_max_tokens` and `moderate_max_tokens` with
  `0 < light < moderate ≤ class`. Malformed as a whole → shipped token bands with its own
  visible toast. **Absent is zero-config** (shipped token bands, silently): a
  percentage-only file is valid.

**Earlier key names.** Before validation, `smart_max_used_percentage`,
`acceptable_max_used_percentage`, and `smart_max_tokens` and `acceptable_max_tokens` in a
`token_bands` row, read as their `light_`/`moderate_` names, and `actions.smart`,
`.acceptable` and `.dumb` as `actions.light`, `.moderate` and `.heavy`. Where both names are set
the new one wins; the old key is then ignored.

Unrecognized keys are permitted and preserved (the setup skill's `apply` seeds this file with
the operator's chosen overrides only, `{}` by default, and repairs it idempotently; the module only
reads it).

**The module's keys (optional).** The module reads four more keys; an absent or invalid one
means its default, so a file without them keeps working. An override example (not the defaults):

```json
{
  "approach_margin": 3,
  "actions": {
    "moderate": { "action": "none" },
    "heavy": { "action": "save-state" }
  },
  "thresholds": [{ "at_percent": 60, "action": "handoff" }]
}
```

- `approach_margin`: percentage points before each boundary (each zone edge and each threshold)
  for the one approach line; a number from 0 (no approach lines) to below 100. The default is in
  `hooks/zone-defaults.ts`. Where an effective token edge sits below the percentage edge, that
  boundary's approach line comes the same points of the basis early in tokens (at a margin of 4 on
  a 400000-token basis, 16000 tokens before the edge); with no known basis there is no
  token-shape approach line.
- `actions.<zone>`: `action` is `none`, `save-state` or `handoff`; `block` reads as `none` with its text dropped, and any other value is ignored. Optional `text`
  replaces the default wording, which names the action. The
  action's sentence appears at that zone's crossing and
  restatement, never on an approach line, labeled "operator setting for the `<zone>` zone".
  Default: `none` everywhere.
- `thresholds`: extra boundaries at a percentage that is not a zone edge (`at_percent`, 0 to
  100), each with an `action` and optional `text`; each fires once per cycle like a zone
  boundary and has its own approach line.
- `staleness_seconds`: how long each snapshot stays fresh, which sets its `valid_until`; a
  number from the writer's 60-second rewrite floor up to `staleness_max_seconds`. The default and
  the cap are in `hooks/zone-defaults.ts`. The one-day cap is judgment, not a measured limit: it
  keeps `valid_until` a real date and bounds how long a dead session's zone reads as fresh.

**Consumers never read `zones.json`.** They read the published `zone` and `bands` from a fresh
snapshot (or the status tool), which already reflect the file and the defaults. A consumer that
cannot invoke this plugin's `context-zone.sh` under plugin cache isolation carries a generated copy
of the shell reader (`lib/context-zone.sh`) or the mod reader (`lib/context-zone-reader.ts`),
neither of which holds a number.

Resolver invocation (for same-plugin or path-provisioned callers):

```bash
bash "<plugin-root>/scripts/context-zone.sh" <session_id>   # prints one zone word
```

## Session-id discovery (how a consumer learns its own id)

A skill learns its session id via the **`${CLAUDE_SESSION_ID}` substitution** in skill markdown
content. The skill body interpolates it into the snapshot path directly. Pointer:
<https://code.claude.com/docs/en/skills#available-string-substitutions>.

**Fallback:** when the substitution is unavailable (older Claude Code, non-skill context, or the
literal string `${CLAUDE_SESSION_ID}` survives unexpanded), the consumer must not guess a session
id. It takes the **unknown/conservative path** exactly as if the snapshot were absent.

## Idle sessions

The module writes only while something happens: after a tool call, after a response, during a
turn and at the session's end. A live-but-idle session's snapshot therefore passes its
`valid_until` and resolves `unknown` until the next turn writes it again. That is correct
fail-open behavior, not a bug. An idle session asking for a zone gets a fresh snapshot from its
next tool call, which the question itself usually is. A session that has ended keeps its last real
reading on disk until it ages out. The writer's stale-file pruning cutoff (14 days) is deliberately
far above the staleness window, so idle sessions' files are never deleted out from under them.

## Sessions with no writer (`unknown` is structural)

The single capture channel is the module, so **a session where the module does not run has no
instrument at all**. No snapshot is written for it, and this contract resolves `unknown` for that
session permanently. The module runs wherever a mod runs (the mods pointer below); it does
not run:

- **In a WSL session of the Desktop app** (the WSL pointer below).
- **Where mods are off**: on a build too old for mods, or wherever a setting, flag, policy or Claude Code itself turned mods off (the pointer below). The
  PostCompact marker, a settings hook, still runs there wherever settings hooks do.
- **Where the plugin is not enabled** for the session, for example a project that disables it in
  `enabledPlugins`, or a cloud session the plugin does not reach. A cloud session that does load
  the plugin runs its hooks, per the table at the pointer below; no run of the module in a cloud
  session has been made.

- **Pointer**: [mods overview: where mods run](https://code.claude.com/docs/en/plugins/mods/overview#where-mods-run)
  and [turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off).
- **As of**: 2026-10-03, Claude Code 2.1.288.
- **Recheck trigger**: that table changes a row, or that section changes what stops a mod.
- **Pointer** (WSL sessions): for whether plugins load in a WSL session of the Desktop app, see
  [Claude Code Desktop in WSL: What works in a WSL session](https://code.claude.com/docs/en/desktop-wsl#what-works-in-a-wsl-session).

This is not a degraded install and not a missing dependency. Before the module, the only writer
was a statusline tee, and `reference/cloud-headless-capture.md` records the channel inventory made
then: every channel checked, its live URL, the date read, what it does and does not carry, and why
the OpenTelemetry `claude_code.api_request` event and the session transcript, which do carry live
occupancy, still cannot supply a snapshot.

**What a consumer must do.** Nothing changes about the resolution rules. `unknown` still means
there is no reading, and each consumer takes the path it states for it. What changes is how a
consumer *reports* it:

- Report `unknown` in such a session as **"no instrument in this environment"**, never as a defect,
  a broken install, or a reason to ask the operator to fix something.
- **Never synthesize a zone from another source.** Each reachable near-substitute requires
  inventing or trusting something the channel does not supply: the OpenTelemetry
  `claude_code.api_request` event carries live per-session token counts but no window size and no
  local sink, so a zone from it needs a fabricated denominator; the session transcript reachable
  through the documented `transcript_path` hook field carries the right numbers behind an entry
  format we do not treat as a stable interface, where a field can keep its name and stop meaning
  full-context occupancy with nothing to detect it; and the OpenTelemetry token metric is
  a cumulative counter, not occupancy. A wrong zone is strictly worse than `unknown`: `unknown`
  sends each consumer to the path it states for a missing reading, while a misread occupancy can
  read `light` on a nearly full window.
- **`unknown` carries no direction.** It is not evidence of a full window and not evidence of an
  empty one. A consumer that wants a fork or handoff trigger in an environment with no instrument
  must drive it from something else, either an explicit operator request or an observation it
  makes itself, and must not present that trigger as instrument-backed.

**Telling structural absence from breakage.** Both print `unknown`, and the discriminator is on the
writer side: whether the module runs in the session. A session with the module loaded has the
`mcp__context-usage__status` tool in its own tool list (deferred names included).

- **The tool is absent** (the module does not run here, or a policy refused its tool): structural.
  Report "no instrument in this environment" or "mods off", and never offer a fix the session
  cannot apply.
- **The tool is present, and after a tool call there is still no fresh snapshot**: a real defect,
  usually a missing `node` or an unwritable `~/.claude/context-usage/context/`. Run
  the bundled checker and `scripts/check-mod-load.sh` for what the session can check itself
  (`node`, `jq`, whether the mod loads), and ask the operator to run `/context-usage:setup check`, which is user-only, for the
  rest of the diagnosis.
- **The tool is present and answers**: its zone is the module's live reading, and a consumer may
  use it in place of the file.

## Invariants and boundaries

- **Per-session semantics.** One file per session id; no cross-session last-writer-wins collapse.
  Concurrent sessions never contend on the same target (atomic rename protects same-session
  refresh races).
- **Fixed paths, deliberately outside `${CLAUDE_PLUGIN_DATA}`.** The contract directory
  `~/.claude/context-usage/` is a documented cross-plugin artifact location: sibling-plugin
  sessions read it by the documented path, the same for every consumer whatever plugin it belongs
  to. Pointer: for where `${CLAUDE_PLUGIN_DATA}` resolves, see
  <https://code.claude.com/docs/en/plugins/manifest-reference#environment-variables>.
- **No shipped Monitor config.** Consumers that want write-triggered re-evaluation arm their own
  session Monitor on their snapshot path. The plugin ships no `experimental.monitors` entry.
  Monitors is an experimental Claude Code component, and this plugin takes no dependency on one
  until it stabilizes.
- **Staleness is the writer's, never the reader's.** The writer stamps `valid_until` from the
  staleness seconds (`zones.json` `staleness_seconds`, else `hooks/zone-defaults.ts`); readers
  compare their clock with it and carry no staleness number, so writer and readers cannot split.
  It is not reader-configurable. Band
  numbers are tuned in `zones.json`, and the module publishes the result for display and
  consumers alike.

## Consumers

- The plugin's own module (first shipped consumer, see [The module](reader-contract.md#the-module-first-shipped-consumer)), and through it the
  `mcp__context-usage__status` tool, which any session with the module loaded can call as its
  zone lookup.
- The `plugin-quality` audit skill (context-gate: zone-informed dispatch and evidence-flush
  decisions, conservative on `unknown`). It reads the zone through a generated copy
  of this plugin's `scripts/context-zone.sh`. Its co-located `zones-inline-drift.test.sh` lane,
  which runs in the repo's plugin-gate CI job, checks that reader copy's path and fields and the
  evidence-degraded marker path in its skill body against [reader-contract.md](reader-contract.md). That the copy matches
  its canonical, `lib/context-zone.sh`, is a separate gate, `scripts/sync-shared-copies.sh --check`.
- The `session-flow` observer (if enabled). On each measurement it reads the snapshot through its
  generated copy of the mod reader and reports each rise of the published zone, or, when
  `observer_context_percents` lists values, each upward crossing of the published
  `used_percentage`. It reads no host percentage and holds no band.
- The `themes` claude-tv piece (if enabled), whose context band shows the rank of the published
  zone word through its generated copy of the mod reader.
- Status lines outside this repository, such as an operator's chezmoi-managed status line, which
  color the context segment from the published `zone` and, for a stale snapshot of the same
  session, may band the status line's own `total_input_tokens` against the published
  `bands.*_max_tokens` (the stale-edge exception in [Reader interface](reader-contract.md#reader-interface)).

Every reader above shows **no signal** when the snapshot is absent, or stale without that
exception applying: no finding, no band, a neutral color. None falls back to numbers of its own,
so installing
context-usage is what turns their zone signal on.
