# delegation-funnel: two-stage candidate-handoff/v1 scan and bounded Stage 2 dispatch

`/improvement:find` acts as a thin, zero-duplication facade over specialized read-only audit skills.
It runs fast deterministic Stage 1 probes first, fans out Stage 2 LLM-judgment work only to the top
`K` worst-offending dimensions or hotspots in isolated fresh-context subagents, and competes all
candidates on one WSJF scale (`<plugin-root>/skills/find/context/ranking.md`). It never
re-implements a sibling plugin's detector logic.

## Stage 1: deterministic triage (zero LLM judgment)

Run Stage 1 before dispatching any LLM-judgment subagent. Every probe is anchored to
`<target-root>` via `--repo <target-root>` (never the session's working directory when targeting
another repository) and adds `--unattended` in unattended mode.

### Native Stage 1 probes (always available)

- **Churn x complexity hotspots:** run `<plugin-root>/skills/find/scripts/hotspots.mjs` with
  `--repo "<target-root>" --json` per `<plugin-root>/skills/find/context/hotspots.md` (including its
  shallow-history gate and exclusion rules).
- **CI health, disconnected capabilities, and dependency staleness:** when `<plugin-root>/skills/find/scripts/ci-health.mjs`,
  `disconnected.mjs`, or `dependency-staleness.mjs` exist in this plugin, invoke each with
  `--repo "<target-root>" --json` (and `--unattended` in unattended mode). When a script is not
  present yet, fall back to `<plugin-root>/skills/find/context/ci-health.md`,
  `<plugin-root>/skills/find/context/disconnected.md`, and manifest-based staleness inspection.

### Presence-gated Stage 1 probes from owning plugins

Consult each probe below only when its skill is enabled in the session. Never duplicate a missing
plugin's detector inline; when an optional plugin is absent, disabled, or lacks an unattended
contract during an unattended run, emit an explicit `gap:` line naming the plugin and reason.

| Dimension / signal | Owning skill (presence-gated) | Invocation notes and fallback |
|---|---|---|
| Code size, complexity, type debt | `/code-metrics:audit` (if enabled) | Deterministic `--json --all`; absent -> `gap:` line, hotspots stand alone |
| Duplication and clone growth | `/code-metrics:audit-duplication` (if enabled) | Run with `--json --keep --all`; growing clone classes write the hand-off per `<plugin-root>/skills/find/context/unattended.md` "Growing clone classes"; absent or no detector -> `gap:` line |
| Coverage and suppressions | `/code-metrics:audit-coverage` (if enabled), `/code-metrics:audit-suppressions` (if enabled) | Deterministic `--json --all`; absent -> `gap:` line |
| Dead code and comment residue | `/code-tidying:audit-dead-code` (if enabled), `/code-tidying:audit-comment-residue` (if enabled) | `audit-dead-code` feeds shape 1 of `<plugin-root>/skills/find/context/disconnected.md`; absent -> `disconnected.md` greps and records `gap:` |
| Coupling hotspots | `/coupling:reduce` (if enabled) | Run `dry-run` read-only analysis; absent -> `gap:` line |
| Structural layout | `/architecture:improve-layout` (if enabled) | Deterministic layout probe; absent -> `gap:` line |
| Test-suite health | `/testing:audit` (if enabled) | Deterministic audit (omit LLM judge in Stage 1); absent -> `gap:` line |
| Delivery and queue flow | `/work-items:measure-delivery` (if enabled), `/work-items:morning-brief` (if enabled) | Cycle-time and queue signals; absent -> `gap:` line |
| Startup context payload | `/context-budget:audit` (if enabled) | Pass `--measure-only` (writes nothing, installs nothing; exit 4 means SDK absent -> `gap:`); absent -> `gap:` line |
| Docs noise, progressive disclosure, slop, attribution | `/docs-hygiene:audit-noise` (if enabled), `/docs-hygiene:audit-progressive-disclosure` (if enabled), `/ai-slop:audit` (if enabled), `/attribution:audit` (if enabled) | Owning plugins only; absent -> `gap:` / pointer line, never inline docs scanning |

### Consuming `candidate-handoff/v1` envelopes and fallbacks

- **Direct `candidate-handoff/v1` ingestion:** when a probe prints a `candidate-handoff/v1` JSON
  envelope to stdout, read `status` (`ok`, `partial`, or `gap`) rather than relying solely on exit
  code, fold `candidates[]` into the unified pool preserving `id`, `dimension`, `summary`,
  `locations[]`, `evidence`, `rung`, `confidence`, `size_hint`, `human_gated`, and lane
  attribution, and carry every `gaps[]` entry (`code`, `surface`, `detail`) into the report's gap
  lines. Never route a candidate with `human_gated: true` to unattended implementation.
- **Lossless fallback:** when an enabled probe emits an older versioned JSON document or structured
  text report instead of `candidate-handoff/v1`, map its reported fields losslessly into the same
  candidate structure (preserving locations, measured evidence, rung 1-3 for deterministic probes,
  and confidence capped at that rung) without adding model judgment or inventing missing metrics.

## Stage 2: bounded fresh-context fan-out (top-K LLM judgment)

Stage 2 dispatches deeper LLM-judgment audits only where Stage 1 signals justify the context cost.

### Top-K selection and overrides

1. Group Stage 1 signals by dimension and hotspot concentration (strongest evidence rung first:
   rung 1 telemetry, rung 2 churn/CI/staleness, rung 3 structural presence, or user-named target
   surfaces).
2. Select at most `K` worst-offending dimensions or hotspot clusters, where `K` resolves from
   `find_stage2_lane_cap` in the config cascade (`<plugin-root>/reference/config.md`) with bundled
   default **`3`**.
3. **Overrides:**
   - `--dimension <name>` restricts Stage 1 and Stage 2 to the owning skills for `<name>` and is
     not truncated by the cross-dimension top-K cap.
   - `--deep` lifts `find_stage2_lane_cap` and dispatches every enabled Stage 2 skill eligible for
     the current mode and target scope.

### Isolated fresh-context dispatch

Dispatch each selected Stage 2 skill in its own **fresh-context subagent** (never a fork that
carries the full Stage 1 transcript). Seed each subagent with only:

- the anchored `<target-root>` and active narrowing (target scope, size band, `--dimension`),
- the compact Stage 1 hotspot/signal slice relevant to that skill's dimension,
- the run mode (`interactive` or `--unattended`), and
- the return shape: compact candidates carrying `candidate-handoff/v1` fields (lane attribution in
  `evidence`, model-judgment findings labeled rung 4 and confidence `low`) plus any `gaps[]`.

### Presence-gated Stage 2 owning skills

| Dimension | Owning Stage 2 skills (presence-gated) | Unattended contract |
|---|---|---|
| Code / architecture | `/architecture:improve` (if enabled), `/overengineering:audit` (if enabled), `/bugs:scan` (if enabled) | Declare `--unattended`: run `/architecture:improve deepening --unattended` (if enabled) and read its candidate file per `<plugin-root>/skills/find/context/unattended.md` "Architecture candidates"; pass `--unattended` and `--repo <target-root>` to `/overengineering:audit` (if enabled) and `/bugs:scan` (if enabled) |
| Performance | `/performance:go-faster` (if enabled) | Declares `--unattended` |
| Docs, attribution, drift (delegated only) | `/docs-hygiene:audit-noise` (if enabled), `/docs-hygiene:audit-progressive-disclosure` (if enabled), `/docs-hygiene:audit-encapsulation` (if enabled), `/docs-hygiene:audit-derivability` (if enabled), `/attribution:audit` (if enabled), `/codebase-health:audit` (if enabled) | Consult only those declaring unattended mode in `--unattended` runs; skip interactive-only ones with a `gap:` line |
| Operational setup and developer tooling | `/harness-config:audit-instructions` (if enabled), `/harness-config:unhobble` (if enabled), `/harness-config:audit-automation-gaps` (if enabled), `/developer-experience:audit-tools` (if enabled) | `/harness-config:audit-instructions` (if enabled) declares `--unattended`; interactive-only skills (`unhobble`, `audit-automation-gaps`, `audit-tools`) are skipped in unattended runs with a `gap:` line |

**Unattended gate:** in `--unattended` mode, never simulate a user to drive an interactive-only
skill. Skip any enabled skill that lacks an unattended contract and record a `gap:` line naming it.
In both modes, if an owning plugin is absent or disabled, record a `gap:` line and let Stage 1
evidence stand alone.

## Docs and markdown delegation boundary

`/improvement:find` **never** performs inline documentation or markdown scanning: it never audits
READMEs, markdown drift, prose noise, progressive disclosure, AI slop, or attribution itself.

- **When an owning lane is enabled and returns candidates:** fold its returned docs, attribution,
  slop, or progressive-disclosure candidates into the unified WSJF ranked list with explicit lane
  attribution in `Evidence` (for example, `docs-hygiene:audit-noise: ...` or
  `codebase-health:audit: ...`).
- **When no owning lane is enabled (or none returned the candidate):** do **not** put a docs or
  markdown fix into a ranked row. Emit a `gap:` or routing pointer outside the ranked list naming
  the owning plugin (`docs-hygiene`, `codebase-health`, `ai-slop`, or `attribution`) and what it
  would cover.

## External research posture (interactive vs. unattended)

- **Interactive runs:** when ranking or grounding a candidate requires official upstream
  documentation, use the plugin's vendored `<plugin-root>/scripts/fetch-docs.sh` and
  `<plugin-root>/scripts/docs-cache.sh` when present (`fetch-docs.sh --cache ...`, then
  `docs-cache.sh read --index <ref>` followed by `docs-cache.sh slice <ref> <id>...`), and/or
  `/discovery:research` (if enabled). Cache summaries and notes are navigation indexes only: never
  cite a cached summary or note without reading the verbatim section `slice` in the current run.
  When neither vendored docs-cache scripts nor `/discovery:research` (if enabled) are available,
  record a `gap:` line instead of answering from memory.
- **Unattended runs (strictly C1):** **zero live external web fetches.** Ground candidates solely
  in repository evidence, Stage 1/2 outputs, and the consumer's resolved standards and guidance
  layer (`<plugin-root>/reference/standards-contract.md`, plus `/engineering-guidance:load` (if enabled)
  for advisory positions below every standard). Record a `gap:` line whenever external verification
  is unavailable.
