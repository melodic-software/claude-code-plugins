# context-usage

A Claude Code plugin that makes each session's context-window usage observable to Claude itself and
to any session or tool that needs it, so long-running workflows can route demanding work away from a
degraded context **before** quality slips, instead of guessing. Four parts:

- **The module** (`hooks/register.tsx`), a mod: a hooks module Claude Code runs in its own process.
  It shows the person a toast when the session crosses into a worse context zone, tells Claude the
  same when the operator turns on `model_notices` (off by default), answers `/context-usage` and the
  `mcp__context-usage__status` tool, draws an optional band row, and writes the snapshot file. It
  needs a Claude Code build that can run mods; older builds are unsupported. **Pointer**: when
  deciding which build that is, fetch
  [mods overview: turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off)
  live. See [The module](#the-module).
- **Zone reader** (`scripts/context-zone.sh`). `context-zone.sh <session_id>` prints exactly one
  word: `light` / `moderate` / `heavy` / `unknown`: the zone the module published in a fresh
  snapshot, else `unknown`. It holds no band. The module resolves the zone from two band shapes,
  combined conservatively (the worse computable zone wins): percentage bands over
  `used_percentage` and token bands over occupancy (`total_input_tokens + total_output_tokens`),
  whose edges are window-class caps clamped to the band's percentage of the auto-compact window
  and kept under the auto-compaction threshold. The shipped defaults live only in
  `hooks/zone-defaults.ts`; the machine-scope `~/.claude/context-usage/zones.json` overrides them
  key by key. Zones say *where you are*; consumers decide *what to do*.
- **PostCompact marker hook** (`hooks/post-compact-mark.sh`), a settings hook, so it runs where
  mods are off: it writes an evidence-degraded marker next to the session's snapshot, and the
  module reports it beside the zone, which still reports room only. Its row carries a 60-second timeout. The module is the only source of
  zone lines. No part of the plugin denies a tool call.
- **Reader contract** (`reference/reader-contract.md` and `reference/reader-contract-semantics.md`), the authoritative consumer contract: the
  snapshot path pattern, file shape, the `valid_until` freshness rule, fail-open capability detection,
  the zones.json shape, session-id discovery via `${CLAUDE_SESSION_ID}`, and the
  zone-is-not-a-compaction-indicator rule. Its companion
  `reference/cloud-headless-capture.md` is the writer-side channel inventory: why the module is the
  capture channel, which other channels were checked and rejected (with sources and dates),
  including the two that do carry live occupancy and still cannot supply a snapshot, and why
  `unknown` in a session where the module does not run is structural rather than a defect.

This plugin answers "how full is my context and what happens as it fills". For "what is my context
made of" (the startup measurement and the live per-category breakdown), see the `context-budget`
plugin.

## The module

The module decides from the live session's figures in interactive, `-p`, `--bg` and `/loop`
sessions alike. It is the only resolver: `hooks/zone.ts` over the shipped defaults in
`hooks/zone-defaults.ts` and the `zones.json` overrides. A shared fixture
(`scripts/context-zone.fixtures.mjs`) holds the shell reader and the mod reader to the same reading
of a published snapshot.
Tested with `claude plugin test` on Claude Code 2.1.288, and in live runs on 2.1.288: interactive,
`-p`, `--bg` and `/loop` sessions, `/compact`, `/branch` and `--resume` on Linux, and `-p` on
native Windows. The maintainer reviewed and accepted each place those runs differed from the
retired statusline tee, such as an idle session's snapshot going stale where the tee kept
rewriting it. No run was made in the Desktop app, VS Code, a cloud session, or under an
organization's sign-in.

### Lines to Claude

Lines go to Claude only with `model_notices` set to `true`; it is off by default, and then nothing
from this plugin enters Claude's context. Claude can still read the zone from the status tool, and
the person still gets the toast and transcript line below. With it on, a line goes to Claude only at
a boundary, appended to the context of a main-thread tool result or of a prompt; a crossing seen
when a turn ends reaches Claude with the next prompt. With the other options and `zones.json` at
their defaults:

| When | Line |
|---|---|
| The session first reaches a worse zone this cycle | once per zone, "moderate zone (2 of 3)." |
| The session comes within `approach_margin` points (5) of a zone edge or a `zones.json` threshold; where a token band edge decides the crossing, within that many points of the window in tokens | once per boundary, "moderate zone (2 of 3), nearing heavy." |
| The session passes a `zones.json` threshold | once per threshold, "past an operator threshold", with the threshold's action |
| After a compaction (not the precompute kind), and after `/resume` or `/branch` | the verdict, once: after `/resume` or `/branch` only when it is past `light`, unless the session has the compaction marker; after a compaction at any zone, with "compacted" beside it, such as `light zone (1 of 3, compacted)`, once figures arrive, and until then a session with no figures gets "the context reading is unavailable after the compaction, until the next API response." |
| When the module loads into a session that already has turns (a `--resume` launch, a reload, a hooks-worker restart) | the verdict, once, only when it is past `light`; when the session has the compaction marker, at any zone, with "compacted" beside it |
| After `/clear` | nothing: the new session starts in `light` and a fresh cycle |

A dip below a boundary sends nothing and starts no new cycle; only a return to `light` does. An
`unknown` reading sends nothing and changes nothing. Every line carries only the verdict: the zone
word and its rank of three. Past `light`, the verdict lines at a carrier are followed by one options
line:

```text
context-usage: options: record decisions and pending items in a durable file, then continue, /compact, or hand off with /session-flow:handoff, as you and the user choose; /context shows what fills the window. A zone never calls for terser output, fewer agents, or lower quality.
```

The verdict alone pushed Claude toward handoffs and terse delegation
([#7118](https://github.com/melodic-software/claude-code-plugins/issues/7118)), so the line names the
step that keeps state durable and leaves the rest to Claude and the user. A crossing or restatement inside the
approach margin of the next zone adds ", nearing `<zone>`", and an approach line that would repeat
it is not sent. Lines due at
one carrier: a crossing or restatement recorded before a pending restatement merges into it; a
crossing recorded after it is the newer verdict and replaces it. `zone_line_data` adds figures (percent, tokens,
window); by default a line carries none, and it never carries a session id. When a line carries percent or
tokens and the reading's basis is the auto-compact window, one more line follows:
`context-usage: auto-compaction is on, so context use alone is no reason to stop or to trim the task itself; compacting or handing off stays a choice for you and the user.`
A visible count can lead a model to stop or trim its work early
([Prompting Claude Fable 5: rare cases of context-budget concern](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#rare-cases-of-context-budget-concern));
with auto-compaction off or unknown, or a window size alone, the line is left out, and the
operator-mode offer the person sends never carries it. A configured action's sentence
(`zones.json` `actions` and `thresholds`, see the [reader contract](reference/reader-contract-semantics.md#zones-machine-scope-tuning-optional))
appears at its crossing, never before. Subagents get no line. Each line sent to Claude is also written as sent to the debug log
(`claude --debug`).

At a crossing the person gets the continuation menu (continue, `/compact`, `/clear`,
`/session-flow:handoff` then `/clear`) as a 4-second toast, such as
`light → moderate · continue, /compact, /clear or handoff`, and one transcript line Claude does
not read, ending `more: /context-usage`. `context_usage_toast` turns the toast off; the transcript
line stays. Both come right after the response, tool call, prompt or status read (`/context-usage`
or the status tool) that showed the crossing, even when Claude's line waits for the next prompt. A
turn [operator mode](#operator-mode) holds gets neither, and neither does a session whose first
reading is already past `light`, which gets only Claude's line. A crossing already shown in an
unattended turn is not offered again in the next typed turn; Claude gets it at that turn's first
carrier. On every surface but the terminal, where a toast may not show, the crossing is also drawn
above the prompt until the next typed prompt. The Desktop app draws it as one row naming the new
zone in color, with Compact, Handoff, Details and Dismiss buttons; each runs its command, or puts it
in the prompt box when the app refuses to run it. Other surfaces draw the line as one notice row.
`/context-usage` writes the route through `/session-flow:workflow` and
[When your context fills up](https://code.claude.com/docs/en/context-window#when-your-context-fills-up)
as a transcript line Claude does not read.
The menu never reaches Claude: an exit menu in model context prompts the model to
stop, summarize, or hand off, which the instruction-audit catalog flags as check I23.
Claude's options line lists compaction and a handoff as choices beside continuing, never as a
step to take; it is a deliberate exception to I23, decided by the owner in #7118.

### Operator mode

With `zone_report_mode` set to `operator`, a turn a person started by typing (or through the
Remote Control bridge) gets no line. When that turn ends, the line is offered as the prompt box's
suggestion (Tab takes it) and shown as one notice row above the prompt, on every surface and never
as a toast; with text in the box, only the notice shows, and the suggestion is offered again once
the box is empty. Where nobody can take a
suggestion, the line goes to Claude as in automatic mode: `-p` and SDK turns, `/loop` and scheduled
turns, task notifications, a session with no drawing surface, and a suggestion the session reports
it cannot show. A suggestion that was shown but not taken goes to Claude as the ordinary line at
the next turn no person started (a `--bg` launch turn reads as typed, so its suggestion can go
unseen); the next typed turn instead drops it unsent. The module never withdraws a shown
suggestion, so it stays in the box after that hand-off.

- **Pointer**: when checking whether a mod can clear a suggestion it showed, fetch
  [mods reference: mods API methods](https://code.claude.com/docs/en/plugins/mods/reference#mods-api-methods)
  live.

Which apps draw the band's site, `AbovePrompt`, is upstream's render-sites table to say. The
Desktop row was previewed in a Desktop 6.6695.0 session; no probe of this plugin ran in VS Code.

- **Pointer**: [mods reference: render sites](https://code.claude.com/docs/en/plugins/mods/reference#render-sites).
- **As of**: 2026-10-03, Claude Code 2.1.288.
- **Recheck trigger**: the `AbovePrompt` row changes the apps it lists, or a Desktop run of this
  plugin is made.

### The command, the band row and the status tool

`/context-usage` with no argument prints the verdict with its figures, the percent bands beside the
token bands of the session's window class (the worse of the two decides the zone), approach margin,
the band and toast state, and where `zones.json` lives and whether it is present.
Claude reads that reply, as it reads any command's output, so the continuation route and this
README's link go to a separate transcript line Claude does not read. `/context-usage band on` and `band off` set the band row for
the session, and a bare `band` toggles it. The band row is off by default; `context_usage_band`
turns it on. It shows `context-usage: <zone> <n>%` above the prompt, the zone first so a cut row still
shows it, and `context-usage: -` before the first response. Claude can
call `mcp__context-usage__status` for the exact figures from the last API response, the zone,
whether a compaction degraded the evidence, and the bands. Where the session
refuses the tool's registration, the module logs one debug line saying so, and the lines, band and
writes carry on.

- **Pointer**: when checking what can refuse a mod or its registrations, fetch
  [Troubleshoot a mod: refusal messages](https://code.claude.com/docs/en/plugins/mods/troubleshoot#refusal-messages)
  live.

### Prompt-cache status-line segment (optional)

The band row shows no prompt-cache state; this optional status-line segment is the only place the
plugin shows it. `scripts/cache-line.mjs` reads the status line's `prompt_cache` object and prints
one segment:

```text
cache ● warm until 14:32 (1h) · hit 91%
cache ○ cold · next message re-caches ~82k · hit 88% · misses 2 (last: tools_changed)
```

It shows the expiry as a clock time, not a countdown, because Claude Code re-runs the status line
when a warm cache expires; no `refreshInterval` is needed. It prints nothing before the first
response, covers the main conversation only (subagents and workflows have their own, shorter
lifetime the object leaves out), and does not appear in cloud or `-p` sessions, where a status line
does not run. `NO_COLOR` turns its color off. The plugin leaves your `statusLine` setting to you:
`/context-usage:setup apply cache-line` copies the script to `~/.claude/context-usage/cache-line.mjs`
and prints the `statusLine` edit for you to paste, built by the script's `--wire` mode: your existing
command runs first through `--after`, and your other `statusLine` keys stay. It never writes your settings.

- **Pointer**: when checking the fields the script reads, fetch
  [Prompt cache fields](https://code.claude.com/docs/en/statusline#prompt-cache-fields) live; when
  checking where the `statusLine` edit goes, fetch
  [Manually configure a status line](https://code.claude.com/docs/en/statusline#manually-configure-a-status-line)
  live; when checking which settings a plugin may set, fetch
  [changelog 2.1.323](https://code.claude.com/docs/en/changelog#2-1-323) live, the release that
  removed the `subagentStatusLine` setting; when checking what cache state a mod can read, fetch
  [mods API methods](https://code.claude.com/docs/en/plugins/mods/reference#mods-api-methods) live.

The plugin sends no keep-warm requests: each one spends usage to save a rebuild that may never
come. For the lifetime rules and the settings that change them, see
[Prompt caching](https://code.claude.com/docs/en/prompt-caching).

### Telemetry

With `HOOK_TELEMETRY_SINK` set, the module sends envelopes per the
[hook-telemetry convention](../../docs/contracts/hook-telemetry/README.md) to the sink,
fire-and-forget, and only on fires that act:

- `zone-crossing-inject`, status `ok`, for each fire that sends lines, with `hook_event`
  `tool.call` or `prompt.submit` and data `zone`, `previous`, `armed` and `injected: true`; and for
  each operator-mode suggestion shown, with `hook_event` `turn.complete` and data `zone`,
  `previous`, `armed`, `injected: false` and `suggested: true`.

A fire that sends nothing emits nothing, and no record carries a `path` field. A relative sink path
is joined onto the session's project root. Unset, nothing is sent.

### Snapshot writes

The module writes `~/.claude/context-usage/context/<session_id>.json` in the
[reader contract](reference/reader-contract.md)'s shape in process through `$.fs` (temp file +
`$.fs.rename`, lock via `$.fs.write(..., { ifVersion: 0 })`), which replaces it atomically, keeps
the file (`0600`) and directory (`0700`) owner-only on POSIX, and at most hourly prunes files older
than 14 days via `$.fs.list` and `$.fs.remove`. A changed body is written at once; an unchanged one
at most once per 60 seconds. Writes happen after every tool call, at each measurement after a
response, from a 15-second timer that runs only while a turn runs, and at the session's end; an idle
session writes nothing, so its file goes stale at its `valid_until`. They follow the plugin's on/off
switch only: `context_usage_hooks_enabled` and `model_notices` do not stop them, and a project that
disables the plugin in `enabledPlugins` gets no snapshot or lines in its sessions. A session id
outside `[A-Za-z0-9_-]` is never written. When a filesystem write fails, the module logs that once
to the debug log and fails open.

### Published zone for status lines

A status line, or any other reader, can show the zone and its edges from the snapshot without
importing plugin code. Read `~/.claude/context-usage/context/<session_id>.json`, where
`<session_id>` is the `session_id` the status line's own input carries. The file holds these keys
beside `context_window`:

- `zone` is `light`, `moderate`, `heavy` or `unknown`. It is computed from `bands`, and is
  not changed by a compaction: `evidence_degraded` is `true` once the session was compacted.
- `bands` are the edges in force: the defaults from `hooks/zone-defaults.ts` with `zones.json`
  laid over them. The percentage edges are of the basis `context_window.basis_source` names
  (`auto_compact_window` when the engine reports one). The token edges are the effective ones,
  already clamped to the window and kept under `context_window.auto_compact_threshold`, in
  occupancy terms (`total_input_tokens + total_output_tokens`), so a reader can band an occupancy
  count against them with no window math.
- `valid_until` is when the reading goes stale: treat the zone as `unknown` from then on, or when
  the key is missing. The reader needs no staleness number of its own.
- With no file, show no zone signal. With a stale one, show the zone as `unknown`, or, for a
  status line, optionally band the payload's tokens against the stale snapshot's published token
  edges (see the [reader contract's consumers](reference/reader-contract-semantics.md#consumers)). Never
  substitute numbers of your own.

The [reader contract's snapshot example](reference/reader-contract.md#snapshot-file-shape) shows
every key with worked values.

These keys are part of the [reader contract](reference/reader-contract.md#snapshot-file-shape):
they change only with a major version and a changelog entry. They are written whatever
`model_notices` says.

### Where mods are off

Wherever mods are off for a session, whether the build is too old for mods or a setting, flag, policy or Claude Code itself turned them off, the
module does not run: no lines, no band, no status tool, no
module writes. The PostCompact marker, a settings hook, still runs wherever settings hooks do, and
readers read `unknown` and show no zone signal, as the reader contract says. `/context-usage:setup check` reports "mods off" in
that case. `bash "<plugin root>/scripts/check-mod-load.sh"` reports it only for a build below the
floor: a child process cannot see this session's flags or settings, so on a current build it prints
PASS and tells the agent to look for the status tool in its own tool list. A hook that throws passes
its event through unchanged.

- **Pointer**: when deciding what turns mods off, and which of those also stops settings hooks,
  fetch
  [mods overview: turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off)
  and [troubleshoot: check whether mods can load](https://code.claude.com/docs/en/plugins/mods/troubleshoot#check-whether-mods-can-load)
  live.

## Behavior

- **Per-session, atomic snapshots.** One file per session id (no cross-session last-writer-wins);
  readers never see torn JSON (temp file + rename, with a brief retry for the Windows
  rename-over-open-target case). Stale sibling files are pruned with a 14-day cutoff, far above the
  freshness window, so live-but-idle sessions always survive.
- **Path containment.** `session_id` becomes a filename, so the module writes only for an id of
  `[A-Za-z0-9_-]` and skips the snapshot for anything else.
- **Fail-open zone resolution.** Absent, stale, or unparsable snapshots, a missing or non-ISO
  `valid_until`, a snapshot whose embedded `session_id` differs from the requested one, or missing
  `jq` all read `unknown`; the module itself publishes `unknown` for a null `used_percentage`
  (before the first response, or whenever Claude Code reports no figure) or a reading neither shape can use. Consumers take their conservative path on
  data they cannot trust, never a fabricated zone. The shipped bands are declared judgment
  defaults. `zones.json` is the tuning path.
  [The reader contract](reference/reader-contract-semantics.md#zone-is-not-a-compaction-indicator) records
  how the default auto-compact thresholds relate to the bands. **Pointer**: when deciding what those defaults
  are, fetch
  [model config: default auto-compact thresholds](https://code.claude.com/docs/en/model-config#default-auto-compact-thresholds)
  live. The trigger itself is
  operator-tunable, per model as well as globally; the reader contract's tunable
  table records which surfaces we rely on and where to read the rest. The module computes its own
  percentage from token counts: input tokens over the window the engine settled on (the `/context`
  breakdown's `rawMaxTokens`, whichever of the variable, a setting or a per-model value set it), or
  over the model's window when that is unknown, and never takes the upstream percentage. It
  publishes that window as `context_window.auto_compact_window`, so `used_percentage` keeps the
  status line's meaning and the `zones.json` percentages, `thresholds` and approach margin are of
  the auto-compact window as written. The token edges follow the same window: each class cap is
  a ceiling, the edge in force is the lesser of it and the band's percentage of the window, and
  every edge stays under the breakdown's `autoCompactThreshold`, so `heavy` is reachable before
  compaction; a changed window needs no change here. The shell reader `scripts/context-zone.sh`
  prints the published zone. We never read `used_percentage` as a forecast of when compaction will run.
  **Pointer**: when deciding what the status line's percentage is measured against, fetch
  [status line: context window fields](https://code.claude.com/docs/en/statusline#context-window-fields)
  live.
  The reader contract owns those surfaces, their
  verification dates, and the rationale.
- **Integrity boundary.** The snapshot directory is owner-only where POSIX
  modes work; on Windows ACL volumes it keeps the inherited ACLs and other local users could forge
  snapshots. Zones are routing hints. Consumers must never attach security or egress decisions
  to a zone word. See the reader contract's untrusted-data section.

### Process budget

The module's hooks run inside Claude Code. Snapshot writes and their hourly prune run in process
through `$.fs` and start zero child processes. With `HOOK_TELEMETRY_SINK` set, each telemetry
envelope starts one sink process, not awaited: one per fire that sends lines or shows an
operator-mode suggestion. With no telemetry sink set, a tool call or prompt starts no process at
all; a call that writes nothing also writes no file. The snapshot write is awaited inside the
`tool.call` hook, so a slow write holds that one tool result, within Claude Code's own-time limit
for a hook.

- **Pointer**: [mods reference: limits](https://code.claude.com/docs/en/plugins/mods/reference#limits).
- **As of**: 2026-10-03, Claude Code 2.1.288.
- **Recheck trigger**: that section changes a hook's time limit or what happens when it is reached.

`claude plugin test plugins/context-usage` enforces it: the `budget:` case in
`hooks/context-usage.test.ts` asserts, with no telemetry sink set, zero child processes across
writes and calls that write nothing; the `telemetry:` cases assert one envelope per acting fire and
none on other calls; and the `floor:` case asserts the 60-second floor. The tests the module
replaced, and what holds their budget now:

| Retired test | What it held | Held now by |
|---|---|---|
| The statusline tee's suite | The snapshot body, atomic write, rename retry, prune and the processes per render | The `snapshot:`, `floor:` and `budget:` cases in `hooks/context-usage.test.ts` (including atomic temp+rename, rename retry, lock contention/steal, hourly prune, regression guard and zero child processes) |
| The statusline shim's suite | The shim finding the installed tee | Nothing: no shim ships |
| The wiring compose script's suite | Composing a `statusLine` around the shim | Nothing for the shim, which no longer ships. The optional cache segment composes its own `statusLine` with `cache-line.mjs --wire`, tested in `scripts/cache-line.test.sh` |
| The crossing hook's and the PreToolUse gate's suites, process counts included | The crossing lines, the gate and the processes per fire | The line and `budget:` cases in `hooks/context-usage.test.ts`, for the lines and processes. The gate was removed, so nothing holds it |
| The hook-census ceiling on the crossing hook in `.performance/ratchets.json` | Processes per crossing-hook fire | The `budget:` case: 0 processes on a call that writes nothing |

The PostCompact marker is the one settings hook left. Per
[`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md) it fires
once per compaction. Measured on Windows 11 under Git Bash, twelve trials against an interleaved
`bash -c :` floor, old and new interleaved in one loop (2026-09-02): 9 processes to 4, 9.4
spawn-equivalents before and 5.7 after (0.7.34), with `date` replaced by printf's clock (a `date`
fallback below bash 4.2) and `mkdir` and `rm` behind existence guards. Its row keeps its
60-second timeout: an earlier measurement put a hook of this plugin at 22.0 s on Windows with
Defender real-time protection, and a timeout caps a stalled hook without speeding a normal one.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install context-usage@melodic-software
```

Install at user scope, so every session on the machine writes its snapshot. Nothing needs wiring.
`/context-usage:setup check` reports whether the mod runs and what each option is set to;
`/context-usage:setup apply` writes `~/.claude/context-usage/zones.json` with only the overrides
you name (`{}` when you name none), so every key you leave out keeps following the shipped
defaults in `hooks/zone-defaults.ts`.

- **Pointer**: when checking which scope an install without `--scope` uses, fetch
  [plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install) live.

## Requirements

The module needs a Claude Code build at or above the terminal version mods need (older builds are
unsupported). `plugin.json` declares the floor as `engines["claude-code"]`, which only Claude Code
2.1.323 and later read, so `prerequisites.json` holds the same floor in `detect.version.min` of the
entry with `"id": "claude"`, which `scripts/check-mod-load.sh` compares against; the pointer below
is where to re-derive it. Its snapshot writes and the PostCompact marker row need
[Node.js](https://nodejs.org/en/download) on `PATH`, installed on its own: we never count on Claude
Code's install to provide it. The marker and the zone resolver run on Bash (Git Bash on native Windows, so install
[Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows)). The zone resolver,
which `/context-usage:setup check` runs, and `setup apply`'s merge into an existing `zones.json`
need [`jq`](https://jqlang.org/download/) on `PATH`; the module and the marker do not. The optional
prompt-cache status-line segment runs on Node.js too.
`/context-usage:setup check` reports these prerequisites; `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports whether
`node` and `jq` resolve, read-only. Readers own null handling for `context_window` fields.

- **Pointer**: when deciding which Claude Code version mods need, fetch
  [mods overview: turn mods on or off](https://code.claude.com/docs/en/plugins/mods/overview#turn-mods-on-or-off)
  live; when deciding whether a Claude Code install brings a Node.js the plugin could use, fetch
  [advanced setup: install with npm](https://code.claude.com/docs/en/setup#install-with-npm)
  live.

## Configuration

The `userConfig` options:

| Option | What it controls |
|---|---|
| `context_usage_hooks_enabled` | The module's lines and toasts, and the PostCompact marker (default `true`). Snapshot writes continue when it is off. |
| `model_notices` | The module's lines to Claude, and the operator-mode suggestions (default `false`). Off, nothing from this plugin enters Claude's context; the toast, transcript line, band row, status tool and snapshot are unchanged. |
| `zone_report_mode` | `automatic` (default) or `operator`, only with `model_notices` on; see [Operator mode](#operator-mode). |
| `zone_line_data` | What a line carries beside its zone: `percent`, `tokens`, `window` (default `zone`); percent or tokens read against the auto-compact window adds the reassurance line. See the Sonnet 5.5 caveat below the table before adding figures. |
| `context_usage_band` | The band row (default `false`); `/context-usage band on` turns it on for one session. |
| `context_usage_toast` | The toast at a zone crossing and the malformed-`zones.json` toast (default `true`); the crossing's transcript line stays when it is off. |

**Sonnet 5.5 caveat for `zone_line_data`.** In an interactive session on Sonnet 5.5, a line that
carries `tokens` or `percent` puts a running count in front of the model, and a count that shrinks
turn over turn reads as a countdown. That is the cue that can lead a model to stop or trim its
work early, and the reassurance line is the only counterweight; no A/B run has measured how well
it holds on Sonnet 5.5. The default `zone` sends no figure, so leave it there for interactive
Sonnet 5.5 sessions unless you need the numbers in the line itself; the band row and the snapshot
still show them to the person without entering Claude's context. The option and the lines it produces are
the same for every model and every consumer.

Settings outside `userConfig`:

| Setting | Where | Default | What it controls |
|---|---|---|---|
| Zone bands | `~/.claude/context-usage/zones.json` `light_max_used_percentage`, `moderate_max_used_percentage`, `token_bands` (see the [reader contract](reference/reader-contract-semantics.md#zones-machine-scope-tuning-optional)) | `hooks/zone-defaults.ts` | Where each zone starts. |
| `approach_margin` | `zones.json` | `hooks/zone-defaults.ts` | How early the approach line comes, in points; 0 turns approach lines off. |
| `staleness_seconds` | `zones.json` | `hooks/zone-defaults.ts` | How long each published snapshot stays fresh, 60 seconds up to the cap in `hooks/zone-defaults.ts`. |
| `actions`, `thresholds` | `zones.json` | none | An extra sentence at a zone, and extra boundaries. |
| Snapshot file a status line can read | `~/.claude/context-usage/context/<session_id>.json` | on | Written whenever the plugin is enabled; no option stops it. It carries the zone and the bands in force; see [Published zone](#published-zone-for-status-lines). |

`zones.json` also accepts the earlier key names (`smart_max_*`, `acceptable_max_*`) and `actions.smart`, `.acceptable`, `.dumb`, reading them as `light`, `moderate` and `heavy`; a new name wins where both are set, and `/context-usage:setup apply` renames them.

When `zones.json` is malformed (the file does not parse, or a band shape fails validation), each
malformed shape falls back to the shipped defaults. `/context-usage:setup check` reports it in
full. The module also shows the person one toast that names the file and the malformed shape
(`percent`, `token_bands` or both). That toast comes once per distinct file content: saving the same
text again shows no second toast, and a new malformed edit shows one more. Claude gets no line
about it. `context_usage_toast` turns the toast off.

The module reads its options when it loads, and only then. The PostCompact marker hook reads
`context_usage_hooks_enabled` at session start.

- **Pointer**: for when a changed option reloads the module, read the doc comment on `Register` in
  the `claude-code/index.d.ts` types Claude Code writes for its build (see
  [create: get the types for your build](https://code.claude.com/docs/en/plugins/mods/create#get-the-types-for-your-build)).

A bad option value does not switch the module off: a `zone_line_data` item it does not know reads
as that option's default, with one transcript line naming it. An option the module does not
declare, such as a setting left from an older version, is ignored. A choice outside its list, or a
value of the wrong type, is Claude Code's to handle before the module sees it.

- **Pointer**: when deciding what Claude Code does with an option value that does not fit
  `userConfig`, fetch
  [troubleshoot: options do not fit plugin.json userConfig](https://code.claude.com/docs/en/plugins/mods/troubleshoot#options-do-not-fit-plugin-json-userconfig)
  live.

Per-zone actions, their wording, the approach margin and extra thresholds live in
`~/.claude/context-usage/zones.json` beside the bands (shape in the
[reader contract](reference/reader-contract-semantics.md#zones-machine-scope-tuning-optional)). The snapshot path is fixed, and staleness is
the writer's: each snapshot carries `valid_until`, so readers hold no staleness number and it is
not reader-configurable. Band numbers are the one tunable, via
`~/.claude/context-usage/zones.json` (shape in the reader contract); the module publishes the
result in every snapshot, which the operator's own display and every consumer read, so display
and consumers never drift. Disabling everything is
`enabledPlugins` / uninstall.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `context_usage_hooks_enabled` | boolean | `true` | Runs the module's zone lines and toasts and the PostCompact marker hook. On by default; off, none of them acts. Snapshot writes continue either way. |
| `model_notices` | boolean | `false` | Sends Claude one line when the session enters a worse context zone, nears a boundary or passes a zones.json threshold, and restates the zone after a resume, reload or compaction (with no figures yet, says the reading is unavailable). Off by default; the rest of the plugin works either way. |
| `zone_report_mode` | string | `"automatic"` | Acts only with model_notices on. automatic (default) sends the lines to Claude; operator holds them in a turn a person typed and offers the person a ready-made prompt and a notice row when the turn ends. Headless, loop and schedule turns get automatic lines either way. |
| `zone_line_data` | string | `"zone"` | Comma list of what a line carries beside its zone, which every line has: percent, tokens and window. Default zone. A line with percent or tokens, read against the auto-compact window, is followed by a line saying context use is no reason to stop or trim the task. |
| `context_usage_band` | boolean | `false` | Draws the context figure and zone in a row above the prompt. Off by default. Turn it on in /config, or for one session with /context-usage band on. |
| `context_usage_toast` | boolean | `true` | Shows a short toast when the session crosses into a worse context zone, beside the transcript line that records it, and when zones.json is malformed. On by default; off, only the crossing's transcript line remains. |

### How to set these

Set the options above for `context-usage@<marketplace>`, replacing `<marketplace>` with the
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

## Consumers

The plugin's own module is the first shipped consumer, and its `mcp__context-usage__status` tool is
a zone lookup for any session that has it loaded. Next: the `plugin-quality`
audit skill (zone-informed dispatch and evidence-flush decisions, conservative on `unknown`). Any
session or tool on the machine may read the same files under the same contract.

## License

MIT (SPDX-License-Identifier: MIT).
