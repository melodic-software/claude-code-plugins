# Changelog for the Hook Telemetry Contract

Notable changes to the hook-telemetry envelope contract. The envelope is versioned by `schema_version`
(SemVer) and evolves independently of per-hook `data` schemas, which churn additively (README "Forward
compatibility"). Removal, rename, or type-change of a field is a major `schema_version` bump; a field is
marked deprecated here for one minor cycle before removal.

## Published `data` shapes scoped to listed producers, envelope unchanged at 1.1 - 2026-12-14

Wording only; no envelope field or schema changes.

- "Per-hook data" says the producers listed under Implementers publish a `data` schema, and that a
  sink treats any other producer's `data` as an unknown hook's.

## Reserved sink values retired, envelope unchanged at 1.1 - 2026-12-01

Not an envelope field, so no `schema_version` change (README "Versioning").

- **Breaking for sink wiring:** `@session-telemetry` and its alias `@harness-ops` no longer resolve
  to a launcher: session-telemetry is removed from the marketplace, and every value starting with
  `@` is now reserved and skipped. Wire a sink by its path instead.
- The seven session-telemetry audit-hook `data` schemas are removed with their producer.

## Sink wiring wording, envelope unchanged at 1.1 - 2026-11-18

Wording only; no envelope field or resolution rule changes.

- The sink wiring paragraph states the rule (name an installed sink with a reserved value, never a
  variable in the settings `env` value) and points at the env-vars page for how settings `env`
  values reach the environment, in place of restating that page.

## Sink path resolution, envelope unchanged at 1.1 - 2026-11-16

Not an envelope field, so no `schema_version` change (README "Versioning").

- `HOOK_TELEMETRY_SINK` gains the reserved value `@session-telemetry`: the producer resolves it to the
  launcher session-telemetry keeps in its plugin data directory, the most recently refreshed one when
  several installs keep one, and skips the event when none is found. `@harness-ops` stays valid as an
  alias of it and resolves to the same launcher; a launcher in a harness-ops data directory is never
  run. The reference sink, its options and its records are session-telemetry's
  (session-telemetry data, removed with the plugin).
- Producers: `hook::emit_telemetry` in `lib/hook-utils.sh` and context-usage's mod.

## Data schemas, envelope unchanged at 1.1 - 2026-11-10

- `zone-crossing-inject`: the `zone`, `previous` and `armed` values are now `light`, `moderate` and
  `heavy`, the renamed context zones. Records written before keep `smart`, `acceptable` and `dumb`;
  a reader maps those to the new words. No field changed.

## Consumer rule, envelope unchanged at 1.1 - 2026-11-09

- README "Consuming (sink side)" gains a store-anchoring rule: a project-relative store is joined
  onto the main checkout, not the session's working tree, so a linked worktree's rows outlive the
  worktree and a reader in the main checkout counts them. No envelope or `data` field changed.

## Sink path resolution, envelope unchanged at 1.1 - 2026-11-08

Not an envelope field, so no `schema_version` change (README "Versioning"), as with the 1.0 rule.

- `HOOK_TELEMETRY_SINK` gains one reserved value, `@harness-ops`: the producer resolves it to the
  launcher harness-ops keeps in its plugin data directory, the most recently refreshed one when
  several installs keep one, and skips the event when none is installed (#14227). Any other value starting with `@` is reserved and skipped, never joined onto
  the repo root as a relative path.
- Producers: `hook::emit_telemetry` in `lib/hook-utils.sh` and context-usage's mod.

## Data schemas, envelope unchanged at 1.1 - 2026-10-11

- `zone-gate` is retired: context-usage no longer denies tool calls, so nothing emits it, and
  `data/zone-gate.schema.json` is removed (#7135). Records already written keep their envelope;
  the 2026-10-03 entry below describes their `data`.

## Data schemas, envelope unchanged at 1.1 - 2026-10-03

`data` schemas are not version-stamped (README "Versioning"), so this entry carries no
`schema_version`. context-usage's zone lines and gate moved from settings hooks into its mod, which
now produces `zone-crossing-inject` and `zone-gate`.

- `zone-crossing-inject`: added optional `armed` (the worst zone reached in the current cycle
  before the fire) and `suggested` (an operator-mode suggestion was shown). `zone` is always
  present. Emitted only on a fire that sends lines or shows a suggestion, so no record carries an
  unchanged zone or a silent improvement. `hook_event` is `tool.call`, `prompt.submit` or
  `turn.complete`.
- `zone-crossing-inject.path` is **deprecated**: the mod never writes it, and it stays in the
  schema, optional, for records from the retired settings hook. Removing it from the schema is a
  later change under the deprecation policy.
- `zone-gate`: `zone` is the zone a block rule names, no longer always `dumb`; `grace` is the
  module option; `calls_seen` resets when the session leaves the blocked zone, reads as unknown,
  or compacts. `hook_event` is `tool.call`.
- No field removed, renamed or type-changed.

## [1.1] - 2026-09-05

Additive minor: four optional correlation keys on the envelope spine (#3758, closing the thread #930
opened).

- `session_id`, `prompt_id`, `tool_use_id`, `agent_id`: optional strings matching `[A-Za-z0-9._-]+`,
  each copied verbatim from the hook payload by `hook::emit_telemetry` when present and well-formed,
  omitted otherwise. Placed between `duration_ms` and `data`.
- Read from the payload ROOT only: a same-named key nested inside `tool_input` or `tool_response` is
  never taken, so tool-supplied arguments cannot put a value on the spine. Above a 65536-byte payload
  the library reads only the region ahead of the first nested container, which omits `tool_use_id`
  (it follows `tool_input` in the documented payload) rather than guessing it; `session_id` and
  `prompt_id` lead the payload and are unaffected. See #3784.
- The library reads the payload from `HOOK_TELEMETRY_PAYLOAD`, else the producer's `INPUT` variable;
  no producer change is needed for a hook that buffers stdin the fleet way.
- The claude-ops reference sink routes on the spine `session_id` first and falls back to
  `data.session_id`, so envelopes from 1.0 producers keep their route.
- No field removed, renamed, or type-changed; a 1.0 consumer ignores the four keys under the
  tolerate-unknown rule.

## [1.0] - 2026-06-24

Initial published contract.

- Common envelope: `schema_version`, `timestamp`, `hook`, `hook_event`, `status`, `duration_ms`, `data`.
- `status`: documented value set `ok | error | skipped | blocked`, a documented open string, not a closed
  JSON-Schema enum (mirrors `hook_event`), so a future value never trips a schema-derived validator.
- First per-hook `data` schema: `markdown-format` (`tool`, `file`, `findings`).
- Sink path resolution: `HOOK_TELEMETRY_SINK` is a single executable path, absolute or relative to the
  consuming repo root (producer-resolved). Relative is the portable, tracked-wiring form. Not an envelope
  field, so no `schema_version` change.
