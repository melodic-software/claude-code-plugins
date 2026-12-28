# Context usage: reader contract

## Contents

- [Reader interface](#reader-interface)
- [Snapshot file shape](#snapshot-file-shape)
- [Capability detection (fail-open)](#capability-detection-fail-open)
- [Occupancy and combination rule](#occupancy-and-combination-rule)
- [The module (first shipped consumer)](#the-module-first-shipped-consumer)
- [Evidence-degraded marker](#evidence-degraded-marker)

Companion file [reader-contract-semantics.md](reader-contract-semantics.md) covers
[Zone is not a compaction indicator](reader-contract-semantics.md#zone-is-not-a-compaction-indicator),
[Prompt cache](reader-contract-semantics.md#prompt-cache),
[Zones (machine-scope tuning, optional)](reader-contract-semantics.md#zones-machine-scope-tuning-optional),
[Session-id discovery](reader-contract-semantics.md#session-id-discovery-how-a-consumer-learns-its-own-id),
[Idle sessions](reader-contract-semantics.md#idle-sessions),
[Sessions with no writer](reader-contract-semantics.md#sessions-with-no-writer-unknown-is-structural),
[Invariants and boundaries](reader-contract-semantics.md#invariants-and-boundaries), and
[Consumers](reader-contract-semantics.md#consumers).

The consumer-facing contract for the per-session context-window snapshots this plugin produces.
The writer is the plugin's module (`hooks/register.tsx`, a Claude Code mod), which writes through
in process through `$.fs` in interactive, `-p` and `--bg` sessions alike.
`scripts/context-zone.sh` is the bundled shell reader over the same data. Readers are sibling-plugin sessions (e.g. an audit skill deciding
whether to dispatch deep work to a fresh subagent), mods and status lines.

**One resolver, one source of numbers.** Only the module computes a zone. The shipped zone
defaults (percentage edges, window-class token caps, staleness seconds, approach margin, the
token-shape version floor) live only in `hooks/zone-defaults.ts`; the operator's overrides live in
`~/.claude/context-usage/zones.json`, laid over those defaults key by key. Every other reader
consumes the published snapshot (or the status tool) and holds no band, window or staleness
number of its own, so a changed default, override or auto-compact window reaches every reader
with no reader change. Outside the labeled snapshot example, this file states no default value; it
describes the fields and the rules.

**Recheck trigger for every dated record in this contract (this file and [reader-contract-semantics.md](reader-contract-semantics.md)):** re-read the record's pointer, re-derive
the decision, and re-date the record when any of these change. The status line's documented
`context_window` fields, whose names and meanings the snapshot keeps, including the
`used_percentage` formula, and the session usage and version the mods API reports, which the
module maps onto them. The auto-compact trigger,
meaning how the published default thresholds relate to the bands, and which models and environments
compact before the model's context limit. The surfaces that set or turn off the auto-compact
window (the tunable table in [reader-contract-semantics.md](reader-contract-semantics.md#the-trigger-is-operator-tunable)), including per-model values, their units, ranges, and
precedence. The skills substitution table
that documents `${CLAUDE_SESSION_ID}`. The published statements about how a 1M window behaves
across its length, which the band rationale cites when it declines a folklore number. Where mods
run, which decides where a snapshot can be written at all. A release note touching the status
line, mods, compaction, settings, or skills is the usual way one of the first four moves; a
prompting-guide revision or a change to the mods overview moves the last two. The empirical stamps,
the transcript-history check and the capture measurements, are re-run rather than re-read, on the
same triggers. These stamps are probe results with a date, not standing facts.

## Reader interface

- **Snapshot path pattern (fixed):** `~/.claude/context-usage/context/<session_id>.json`
- **Zones file (fixed path, optional):** `~/.claude/context-usage/zones.json`, the operator's
  overrides. Readers never read it; the module does.
- **Freshness rule:** a snapshot is fresh when its `session_id` equals the requested id and the
  reader's clock is before its `valid_until`. A snapshot without `valid_until`, or past it, is
  stale: treat the zone as **unknown** for that decision. The writer sets `valid_until` from the
  staleness seconds in `hooks/zone-defaults.ts`; readers carry no staleness number, and staleness
  is not reader-configurable.
- **Zone and edges:** read `zone` and `bands` from a fresh snapshot. Never recompute a zone from
  `context_window` or `zones.json`, and never inline a default.
- **Stale-edge exception (status lines only):** a status line holding a stale snapshot of its own
  session whose `bands.*_max_tokens` are numeric may band its payload's
  `context_window.total_input_tokens` against those edges for display. This is an input-only
  approximation of the module's occupancy measure, so it reads at most as full as the module
  would; it uses the published edges only, with no version check, window math or number of its
  own. Every other reader treats a stale snapshot as **unknown**.
- **Combination rule (how the module decides):** when both shapes are computable, the worse zone
  wins (conservative-min); when only one is computable, it stands alone; when neither is, the zone
  is unknown.
- **Evidence-degraded marker (fixed path, optional):**
  `~/.claude/context-usage/context/<session_id>.compacted`. Presence means the session was
  compacted. It is read beside the zone, which reports room only; it never changes the zone.
- **Zone vocabulary:** `light` / `moderate` / `heavy` / `unknown`. `unknown` means there is no
  reading: evidence of neither a full window nor an empty one. Each consumer states what it does
  with `unknown`, and none replaces the missing reading with its own estimate of the window.

## Snapshot file shape

One JSON object per session, rewritten atomically by the module (temp file + rename, so a reader
never sees torn JSON). Files are **per-session**, not machine-scope last-writer-wins: concurrent
sessions each own the file named by their `session_id`.

The module writes after every tool call, at each measurement after a response, from a 15-second
timer that runs only while a turn runs, and when the session ends. Writes run in process through
`$.fs` without spawning a child process; where the filesystem is unwritable or mods are off,
nothing is written and readers read `unknown`, as with no file.

Example only: a session on a model with a 1000000-token window whose auto-compact window is
400000 tokens, with no `zones.json`. The values were computed from the shipped defaults when this
was written, to show the arithmetic; `hooks/zone-defaults.ts` holds the defaults in force, and a
reader takes every value from the file, never from this example.

```json
{
  "schema_version": 2,
  "captured_at": "2026-12-04T05:32:48Z",
  "valid_until": "2026-12-04T05:42:48Z",
  "session_id": "abc123",
  "cli_version": "2.1.337",
  "context_window": {
    "total_input_tokens": 60000,
    "total_output_tokens": 3100,
    "context_window_size": 1000000,
    "auto_compact_window": 400000,
    "auto_compact_threshold": 387000,
    "auto_compact_source": "settings",
    "basis_source": "auto_compact",
    "used_percentage": 15,
    "remaining_percentage": 85,
    "current_usage": {
      "input_tokens": 6000,
      "output_tokens": 3100,
      "cache_creation_input_tokens": 9000,
      "cache_read_input_tokens": 45000
    }
  },
  "zone": "light",
  "evidence_degraded": false,
  "bands": {
    "light_max_used_percentage": 50,
    "moderate_max_used_percentage": 75,
    "light_max_tokens": 200000,
    "moderate_max_tokens": 300000
  }
}
```

In the example, `used_percentage` is 60000 of 400000. The token edges are each band's percentage
of the 400000-token basis, held under the 1000000 class row's caps and one token under the
threshold: the light edge is 50% of the basis and the moderate edge is 75% of it, both below the
class caps, so `heavy` arrives before auto-compaction. Under the full
window the same class row would publish its own moderate cap with no change anywhere.

**The published zone (public consumer contract).** `zone`, `evidence_degraded` and `bands` let a
reader such as a status line show the zone and its edges without re-implementing the band lookup
or importing plugin code. The fields are additive, and a reader ignores keys it does not know. A
file without `valid_until` (an older module) is stale: the module rewrites it within one refresh.

- `schema_version`: `2` for this shape. A reader that needs a field checks for the field, not the
  number.
- `zone`: `light`, `moderate`, `heavy` or `unknown`, as the module resolved this body: the
  combination rule over the bands below. It reports room only: a compaction does not change it,
  and `evidence_degraded` reports the compaction beside it. It is as of `captured_at`, so the
  freshness rule still applies: a stale file means `unknown`. A reader also accepts
  `smart`, `acceptable` and `dumb` as `light`, `moderate` and `heavy`: a session still running
  the earlier module writes them, with `bands` under the old key names
  (`smart_max_*`, `acceptable_max_*`).
- `evidence_degraded`: `true` once the module saw a compaction or the marker for this session,
  whatever `zone` says.
- `bands`: the edges in force after `zones.json`. `light_max_used_percentage` and
  `moderate_max_used_percentage` are always present, as `zones.json` (or the shipped default) sets
  them, of the basis the `context_window.basis_source` names. `light_max_tokens` and
  `moderate_max_tokens` are the **effective** token edges in occupancy terms
  (`total_input_tokens + total_output_tokens`, see "Occupancy"): for each band, the
  lesser of the window-class cap and that band's percentage of the basis, and, when
  `auto_compact_threshold` is present, at most one token under it (see "Window-class selection").
  A reader can band an occupancy count against them without window math. They are `null` only
  when the basis is unknown. When the window is smaller than every configured class (no class
  row, see "Window-class selection"), they are the percentage edges with no class cap, and the
  module uses them for the zone.
- They are written whenever the snapshot is, whatever the `model_notices` option says.

- `valid_until`: ISO-8601 UTC seconds (`YYYY-MM-DDTHH:MM:SSZ`), `captured_at` plus the writer's
  staleness seconds; always present from schema version 2. Drives the freshness rule.
- `captured_at`: ISO-8601 UTC write time; always present. A write
  whose other fields are unchanged since the last one happens at most once per 60 seconds (the
  writer's no-change floor), and the timer ticks every 15 seconds, so during a turn `captured_at`
  trails the latest reading by up to 75 seconds, well inside the freshness window.
- `session_id`: always present; also the filename stem. The module writes only for an id of
  `[A-Za-z0-9_-]`, and an id outside that class gets no file.
- `cli_version`: the Claude Code version the session reports, present only when it is a
  non-empty string; absent otherwise, never guessed. It gates the token shape (see "Version
  floor"), so an absent one is not a defect. It just leaves the percentage shape standing alone.
- `context_window`: always present, built from the session's live usage in the status line's field
  names and meanings: `total_input_tokens` and `total_output_tokens` (absent before the session's
  first response), `context_window_size`, `used_percentage`, `remaining_percentage` and
  `current_usage`, plus `auto_compact_window`, the one field the status line does not carry. A
  field the status line adds later does not appear here until the module maps it. A null
  `used_percentage`, `remaining_percentage`, or `current_usage` is a normal
  state, not a defect; the capability table below says what each one does to the zone. A body
  with null figures never replaces a file that has them. Pointer: for the field meanings and when each field is
  null, see <https://code.claude.com/docs/en/statusline#available-data>.
- `context_window.used_percentage`: the module computes it from token counts, never from the
  percentage the mods API reports: `total_input_tokens` over `auto_compact_window` as a whole
  percentage, rounded and capped at 100: the status line's meaning from Claude Code 2.1.336 on,
  whatever build writes the snapshot. `null` when
  `total_input_tokens` is absent. `remaining_percentage` is 100 minus it.
- `context_window.auto_compact_window`: the window `used_percentage` is measured against, in
  tokens: the window the engine settled on (see "The module follows the effective window" in [reader-contract-semantics.md](reader-contract-semantics.md#the-trigger-is-operator-tunable)),
  `context_window_size` when the breakdown reports auto-compact off, and equal to it when the
  window is not lowered. Absent when the engine
  reports no window, a non-positive one, or one above `context_window_size`; `used_percentage`
  is then of `context_window_size`. A reader that labels the percentage names this window.
- `context_window.basis_source`: what the percentages and the effective token edges are of:
  `auto_compact` (the engine's auto-compact window), `full_window` (the breakdown reports
  auto-compact off, so the basis is `context_window_size`), or `fallback` (no usable breakdown;
  the basis is `context_window_size`, and the reading is degraded). Always present.
- `context_window.auto_compact_threshold`: the token count at which auto-compaction runs, as the
  breakdown reports it; absent when it is not reported or auto-compact is off.
- `context_window.auto_compact_source`: which surface set the auto-compact window (the
  breakdown's `autocompactSource`, such as `env` or `settings`); absent when not reported.

> **Why the module computes the percentage.** The status line's `used_percentage` changed basis
> in Claude Code 2.1.336, from `context_window_size` to the auto-compact window, while on
> 2.1.339 the mods API's `$.session.usage()` `percent` still reads against the model's window. A
> percentage computed from the counts and published beside its window keeps the snapshot's
> meaning fixed whichever basis an upstream percentage moves to.
>
> - **Pointer**: when deciding what the status line's percentage is measured against, fetch
>   [status line: context window fields](https://code.claude.com/docs/en/statusline#context-window-fields)
>   live; for the mods API's `percent`, the per-build mod types (`SessionContextUsage`).
> - **As of**: 2026-12-08, Claude Code 2.1.339
> - **Recheck trigger**: a release note touches the status line's `context_window` fields or
>   `$.session.usage()`.
>
- **File modes and siblings.** The snapshot file is owner-only (`0600`) and the directory `0700`
  where POSIX modes work. For each write the writer creates a lock file,
  `.<session_id>.json.lock`, and removes it when the write ends; one is left behind only when that
  removal fails, and the next write steals it once it is 60 seconds old. It writes through a temp
  file, `.<session_id>.json.tmp.m<seq>-<hex>`, removed after the rename. A `.<session_id>.json.last` file is one that versions before 0.11.0
  left behind; the writer's hourly prune deletes it, and every lock file, after 14 days. Readers
  read only `<session_id>.json` and `<session_id>.compacted` and ignore every file whose name
  starts with a dot.
- Treat all values as **untrusted data**: parse with a JSON parser; validate any value against its
  documented format before handing it to a lenient parser (the bundled shell reader format-gates
  `valid_until` to strict ISO-8601 before date parsing, and requires the embedded `session_id` to
  equal the requested one); never pass snapshot values to anything that executes them (`eval`,
  `sh -c`, a string-built jq program) and never string-interpolate them into a prompt.
- **No writer authentication exists.** The directory is owner-only where POSIX modes work
  (`chmod 700`, best-effort); on filesystems without them (e.g. Windows ACL volumes under Git
  Bash) other local users could read or forge snapshots. A forged-but-well-formed snapshot is
  indistinguishable from a real one; the zone is a routing hint, so the worst case of forgery is
  a wrong dispatch decision, never an egress or execution decision. Consumers must not attach
  security decisions to zone words.

## Capability detection (fail-open)

A reader checks only the snapshot-wide rows before every zone-informed decision; on any of them
the zone is **unknown**, and otherwise it is the published `zone`:

| Observation (reader) | Effect |
|---|---|
| Snapshot absent, stale (no `valid_until`, or now at or past it), or unparsable | **unknown** |
| Embedded `session_id` not equal to the requested id | **unknown** |
| jq (or equivalent JSON parsing) unavailable to the consumer | **unknown** |
| `zone` missing or not a zone word | **unknown** |

The module classifies the rest when it resolves `zone`. Capability is **per shape**, because the
combination rule below already says what to do when only one shape is computable. A row that
dropped straight to `unknown` on a single missing field would contradict it:

| Observation (module) | Effect |
|---|---|
| `used_percentage` null (before the first response, or whenever Claude Code reports no figure) | **unknown** (snapshot-wide: a compacted session's numbers are not evidence for either shape) |
| `current_usage` null with `used_percentage` known (no usage breakdown) | zone from the percentage, `basis_source: fallback` |
| `used_percentage` missing / non-numeric / outside 0–100 | **percentage shape not computable** |
| `total_input_tokens` / `total_output_tokens` null, missing, non-numeric, or negative | **token shape not computable** |
| `context_window_size` null, missing or non-positive | **token shape not computable** |
| `cli_version` absent, non-numeric, or below the version floor (see below) | **token shape not computable** |
| occupancy greater than `context_window_size` | **token shape not computable** |
| Both shapes computable | combine per the combination rule (worse zone wins) |

A "not computable" shape drops out of the combination rule; the surviving shape stands alone, and
`unknown` follows only when neither survives. Absurd values fail open, never closed: the consumer
never skips its conservative path on data it cannot trust, and never fabricates a zone. `unknown`
means there is no reading, and each consumer then takes the path it states for `unknown`.

## Occupancy and combination rule

The contract carries two zone shapes because the two underlying measures answer different
questions. Never equate them without normalizing:

- **Percentage shape**: `context_window.used_percentage` against the percentage bands. We rely on
  it counting the input side only, and read it as *distance to compaction*, because compaction
  thresholds key off the same accounting. Pointer: for how the percentage is computed, see
  <https://code.claude.com/docs/en/statusline#context-window-fields>.
- **Token shape**: **occupancy**, defined as `total_input_tokens + total_output_tokens`, against
  the window-class token bands. Occupancy counts both directions because both occupy the window,
  and we treat quality loss as tracking **absolute tokens in context, not window fraction**. It
  answers *distance to quality loss*. That is also why the token caps are absolute numbers
  selected by window class rather than percentages: 50% of a 1M window is a materially different
  cognitive state than 50% of a 200k window. This is a declared judgment: no published study
  compares absolute tokens with window fraction, and Anthropic publishes no context-quality
  threshold. Recheck trigger: Anthropic publishes a context-quality threshold, or a study compares
  the two.

**Window-class selection:** the module uses the band row whose class key is the **largest one ≤
`context_window_size`** (the full window, because context rot is a property of the model, not of
where compaction is set). A window smaller than every configured class has no row, so its token
edges are then the percentage edges with no class cap (never borrow a larger class's looser bands).

**Effective token edges.** A class row's values are **ceilings**, not the edges themselves. Each
band's token edge is the lesser of its class cap and that band's percentage of the basis
(`pct × basis / 100`, the basis `context_window.basis_source` names), and, when
`auto_compact_threshold` is present, at most one token under that threshold. The token shape can
therefore only bring a zone earlier than the percentage shape, never hold it back, and `heavy` is
reachable before auto-compaction runs. Lowering or raising the auto-compact window moves the
edges with it; no edge is ever published past the point compaction runs. When the threshold
clamps an edge, the module shows one toast. The published `bands.*_max_tokens` are these
effective edges.

**Combination rule:** when both shapes are computable,
the worse zone wins (conservative-min); when only one is computable, it stands alone; when
neither is, the zone is unknown. Rationale: the two shapes disagree exactly when one measure has
information the other lacks (a deep window made mostly of cache reads, a small window near compaction), and
a routing hint must degrade toward caution, never toward optimism.

**Version floor:** we read `total_input_tokens` / `total_output_tokens` as *current context
occupancy* only from the version floor on (`TOKEN_SEMANTICS_MIN_VERSION` in
`hooks/zone-defaults.ts`; the source note below gives the basis). Before
that they were cumulative session totals, which would misfire the token bands badly. Cumulative
semantics are **not observable from the numbers**: a cumulative 170k in a 200k window is a
perfectly plausible current occupancy, sits inside the window, and resolves `heavy` while the live
context may be in the light zone. So the token shape requires
an explicit version signal: the snapshot's `cli_version`, the Claude Code version the session
reports to the module (Pointer: `$.session.version()` in
<https://code.claude.com/docs/en/plugins/mods/reference#mods-api-methods>. As of: 2026-10-03,
Claude Code 2.1.288. Recheck trigger: that table renames or drops the method). **The token shape is
computable only when
`cli_version` is present, purely numeric dotted, and at or above the floor**
(`TOKEN_SEMANTICS_MIN_VERSION` in `hooks/zone-defaults.ts`); absent, malformed, or older leaves
the percentage shape to stand alone.

> **Source of the 2.1.132 floor.** We do not trust `total_input_tokens` /
> `total_output_tokens` as current occupancy below Claude Code 2.1.132, the release whose
> changelog entry names the statusline token-count fix.
>
> - **Pointer**: when deciding where the floor sits, fetch
>   [Changelog 2.1.132](https://code.claude.com/docs/en/changelog#2-1-132) live; for the fields'
>   present meaning,
>   [status line: context window fields](https://code.claude.com/docs/en/statusline#context-window-fields).
> - **As of**: 2026-10-11
> - **Recheck trigger**: any change that relaxes the floor, or the changelog entry moves or is reworded.

**Plausibility guard (independent, retained):** **occupancy greater than `context_window_size`
also marks the token shape not-computable**. That is corrupt or forged data, and it catches what
a version field cannot (there is no writer authentication, so `cli_version` is untrusted like
every other snapshot value). The module implements both gates.

**Band provenance:** the shipped class caps in `hooks/zone-defaults.ts` are **declared
judgment**, not benchmark-derived constants, and they are ceilings: the effective edge is the
lesser of a cap and the band's percentage of the basis (see "Effective token edges"), so a cap
bites only when the basis is large. Anthropic's system cards for the current Claude models give no
per-length long-context scores (the pointer below names the sections); as observed 2026-10-09,
and again for the Fable 5.2 card on 2026-11-09, each card reports one aggregate ProgramBench
score, an agentic task whose episodes run up to the full 1M window. The published per-length data
is retrieval and graph traversal, not agentic work, and no study we found links those scores to
agentic task quality. We read two such sources, both at the pointer below, and set the 1M-class
caps by two rules:

- The `light` cap is our judgment, not a benchmark length. It was once the last length at which
  retrieval scores were still near their best, 128K, which is early in a 1M window, so sessions read
  `moderate` far below the point where the `heavy` advice applies. We raised it so that `moderate`
  starts closer to the `heavy` edge. Retrieval scores have already dropped by the raised cap, so a
  reader whose work is long-context recall should lower it in `zones.json`. The 200K row and the
  percentage bands did not change.
- The `moderate` cap sits below the first MRCR length at which both Claude rows scored under one
  half. Below it, scores sag without a measured cliff, so a reading between the two caps is
  `moderate`, not `heavy`; a lower `moderate` cap would read `heavy` early in a 1M window with no
  evidence for current models or agentic work.

The 200k-class caps are declared judgment defaults with no measured basis. `zones.json` is the
correction path. Where a 200k-class cap and the matching percentage of a 200k basis agree, that is
coincidence, not validation. Read the current caps from `hooks/zone-defaults.ts`; this file does
not restate them.

- **Pointer**: when re-deriving a 1M-class cap, fetch live:
  [Context Arena, 8 needles](https://contextarena.ai/api/needle-summary?needles=8), the Claude
  Opus 5 and Claude Sonnet 5 rows; [Gemini models](https://deepmind.google/models/gemini), the
  Gemini 4 Argon table's Opus 5.5 and Fable 5.1 GraphWalks BFS rows; the absence of per-length data, the
  [Opus 5.5 system card](https://www-cdn.anthropic.com/fc1b44717c85dc068bc6ba5024219938094694bd/Claude%20Opus%205.5%20System%20Card.pdf)
  section 8.10, the [Fable 5.1 system card](https://www-cdn.anthropic.com/0339e6a7c5c7b87f5c07798616dc32c215d14235/Claude%20Fable%205.1%20&%20Claude%20Mythos%205.1%20System%20Card.pdf)
  section 8.11 and the [Fable 5.2 system card](https://www.anthropic.com/document/claude-fable-5-2-mythos-5-2-system-card)
  section 8.10. For the 200k row, correlate with [AI Hero, "Smart Zone"](https://www.aihero.dev/ai-coding-dictionary/smart-zone)
  and [Geoffrey Huntley, "Ralph"](https://ghuntley.com/ralph/); no docs page covers where quality
  degrades on a 200K window as of 2026-10-04.
- **As of**: 2026-10-09; 2026-11-09 for the Fable 5.2 card (read as extracted text, charts excluded)
- **Recheck trigger**: Opus 5.5, Fable 5.1 or Sonnet 5.5 appear on Context Arena; Google's table
  splits the 256K-1M GraphWalks bin; a new or revised
  Anthropic system card publishes per-length scores; or a docs page starts covering where quality degrades on a 200K window, at which point the
  200k row's pointer moves there.

## The module (first shipped consumer)

The plugin's module (`hooks/register.tsx`, a Claude Code mod, so it needs a Claude Code build that
can run mods) is the
first shipped consumer and the only resolver. It decides from the live session's figures, the
same ones it writes to the snapshot (`hooks/zone.ts`, over the defaults in
`hooks/zone-defaults.ts` and the `zones.json` overrides). The shared reader fixture
`scripts/context-zone.fixtures.mjs` (generated from the repo's `lib/context-zone.fixtures.mjs`)
holds the shell reader and the mod reader to the same reading of a published snapshot. Where mods
cannot load (see the setup skill's module check), none of the following runs except the
PostCompact marker.

- **Pointer**: when deciding which Claude Code builds can run mods, fetch
  [mods overview: turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off)
  live.

- **Zone lines** (on each tool result of the main conversation and each prompt; the model channel
  below only with the `model_notices` option on, which is off by default): on a transition
  into a zone worse than any this session has already reported, report the crossing on **two
  channels with two audiences**. The **model channel** (the `context` a `tool.call` or
  `prompt.submit` hook adds) carries by default the zone word and its rank of three, and past
  `light` one options line after the verdict lines at a carrier (below). A
  line carries no figure unless `zone_line_data` adds one (percent, tokens, window); it never
  carries a session id. When a verdict line carries percent or tokens and the reading's
  `basis_source` is `auto_compact`, one reassurance line closes the carrier's lines, after any
  options line: context use alone is no reason to stop or trim the task, and compacting or
  handing off stays a choice. The operator-mode offer leaves it out. Beside the
  crossings the module sends one approach line per boundary per cycle (`approach_margin`
  percentage points before it), one line per `thresholds` entry passed, and the verdict restated
  once after an in-process resume and on a reload or a worker respawn (a load with earlier
  turns), only when it is past `light`; once after a compaction (not a `precompute` one), and on
  any of those loads when the session has the marker, at any zone. Each line
  sent is also written as sent to the debug log. Lines due
  at one carrier: a crossing or restatement recorded before a pending restatement merges into it;
  a crossing recorded after it is the newer verdict and replaces it. After
  `/clear` it sends nothing: the new session starts in `light`. Lines go to the main conversation
  only, never to a subagent. In `operator` report mode a turn a person typed holds the lines and
  offers them as the prompt box's suggestion plus a notice row when the turn ends; headless,
  loop, schedule and notification turns get the lines either way. The **operator channel** (a
  transcript line Claude does not read and a toast, plus a notice row on every surface but the
  terminal, where a toast may not show) carries the same crossing plus the continuation menu that
  is the human's call to make (continue / `/compact` / `/clear` / `/session-flow:handoff` then
  `/clear`), at the reading that saw the crossing rather than at the carrier that takes Claude's
  line (a measurement, a tool call, a prompt, or a `/context-usage` or status-tool read), and not
  for a first reading already past `light`, which has no earlier zone to name. A crossing already
  shown in an unattended turn is not offered again as a typed turn's suggestion. The
  transcript line ends `more: /context-usage`. `/context-usage` replies with the verdict, its
  figures and the settings in force only, because a command's reply is stored as a transcript row
  Claude reads; it writes the router pointer and the docs link as a separate transcript line
  Claude does not read. The menu does not say which option fits when, so that line says to route
  the next step with `/session-flow:workflow` (if enabled). Without session-flow, we send the
  operator to the docs section on a filling context and restate none of it. Pointer: for the
  command reply reaching the model and `$.ui.log` not, see the `CommandRunResult`, `CommandOutput`
  and `ui.log` doc comments in the build's `claude-code/index.d.ts` types. Pointer: for what to do
  when the context fills up, see
  <https://code.claude.com/docs/en/context-window#when-your-context-fills-up>. **Neither the
  person's menu nor the
  router pointer ever reaches the model channel.** I23 of `/harness-config:audit-instructions`
  holds that a menu injected into model context manufactures the model's own initiative to stop,
  summarize, or hand off. The options line below is a deliberate, owner-decided exception to that
  row (2026-10-11, issue #7118): an audit that flags it records it as this known exception rather
  than a new finding. By default the module sends the
  verdict, any operator-configured `zones.json` action, and past `light` one options line: record
  decisions and pending items in a durable file, then continue, `/compact`, or hand off as the
  model and the user choose, and a zone never calls for terser output, fewer agents, or lower
  quality. The verdict alone, with no such line, pushed the model toward handoffs and terse
  delegation (observed 2026-10-11, issue #7118), so the line states the durable-state step and
  says what a zone does not mean; it lists compaction and a handoff only as choices beside
  continuing. `/session-flow:workflow` and the user's own instructions own when to compact or hand
  off. The model
  channel never says the user has seen the menu. No documented hook behavior tells a hook whether an operator is present, so a delivery
  claim would be a fact the hook cannot know. Silent while the zone is unchanged, improving, or
  `unknown`. **Hysteresis**: the gate is the worst zone already *reported*, not the zone last
  *seen*. That marker decays only when the session returns to `light`, the bottom of the ladder.
  Occupancy does not climb monotonically, so a session sitting on a band edge crosses it
  repeatedly; without the rule each re-crossing reads as a fresh transition and re-injects the
  guidance block. A `/clear` needs no rule: it starts a new session id, hence a fresh baseline.
  The rule is a declared judgment default, on the same footing as the bands above and with the
  same provenance status. **The property**: within one arming cycle each
  zone is announced at most once, and only a return to `light` opens a new cycle. A genuine
  recovery followed by a relapse therefore re-injects exactly once for the band it relapses into,
  from any armed band. **The residual**: at the `light`/`moderate` edge a flap and a full recovery are the
  same observation, so a session oscillating there re-announces `moderate` once per down-up cycle;
  the hook sees one word per observation, never the occupancy behind it, and separating those two
  cases needs a numeric deadband or a dwell the single-observation recovery could not survive.
- **No gate**: the module never denies a tool call. A zone is reported, never enforced.
- **PostCompact marker** (a settings hook, so it runs where mods are off): writes the
  evidence-degraded marker file (below).
- **The zone lines report the marker beside the zone**: when the marker exists, or the module saw
  the compaction itself, the lines, toast and band row add "compacted" beside the resolved zone,
  and the verdict is restated once at any zone, so the marker is never write-only. The zone itself
  stays the room reading.
- **Status tool** `mcp__context-usage__status`: returns the session's latest figures (the last API
  response's), its zone, whether the evidence is degraded, the bands in force (the effective token
  edges as `light_max_tokens` and `moderate_max_tokens`, `null` when the basis is unknown), the
  approach margin, and the same `valid_until`, `schema_version`, `auto_compact_threshold`,
  `auto_compact_source` and `basis_source` the snapshot carries, as JSON. A zone lookup for a
  session that has the module loaded; it has no switch.

Module state (last-seen zone, armed rank) lives in the module's memory, per session
id; it is plugin-private and not part of this contract. The module adds no new snapshot
semantics.

- **Pointer**: for how a mod works and the mods API methods the module calls, see
  [mods overview: how a mod works](https://code.claude.com/docs/en/plugins/mods/overview#how-a-mod-works)
  and [mods reference: mods API methods](https://code.claude.com/docs/en/plugins/mods/reference#mods-api-methods).

## Evidence-degraded marker

`~/.claude/context-usage/context/<session_id>.compacted`, written by the PostCompact hook,
last-write-wins per session. On Claude Code 2.1.323 and later a subagent compaction writes no
marker: its payload carries `agent_id`
([changelog 2.1.323](https://code.claude.com/docs/en/changelog#2-1-323)), and it leaves the main
session's context whole. Earlier builds send no `agent_id`, so there a subagent compaction still
writes the main session's marker.

```json
{ "compacted_at": "2026-07-26T12:00:00Z", "trigger": "auto", "hook_event_name": "PostCompact" }
```

`trigger` is `manual` | `auto` | `unknown`. **Presence alone is the signal**: a consumer that
finds the marker knows earlier conversation survives only as a summary, so constraints stated only
in conversation may be gone, whatever the zone says (see [Zone is not a compaction indicator](reader-contract-semantics.md#zone-is-not-a-compaction-indicator) for why). The zone keeps
reporting room; each consumer decides what the marker means for its own routing. Consumers should not gate on `compacted_at` freshness. Compaction's evidence
loss does not expire with time in the same session. The marker is part of this contract's
documented interface (fixed path, same character-class and trust rules as snapshots); it closes
the documented gap
that the snapshot alone cannot reveal compaction. Housekeeping: the writer hook prunes sibling
markers older than 14 days on each write, the same cutoff the snapshot writer applies, far
above any live session's horizon, so a marker is never deleted out from under the session it
describes.

**Do not differentiate on `trigger`.** Evidence degradation is trigger-independent: the marker's
rationale is that the evidence is already gone from the model-visible context, which holds
identically for a steered `/compact` and an auto-compact. Consumers therefore treat all three
values the same, and that sameness is deliberate, not an omission. The writer
(`hooks/post-compact-mark.sh`) records the field and writes the marker whatever the trigger: a hook
cannot observe intent, and a marker written conditionally stops being evidence, so there is no
boundary-timed carve-out.
