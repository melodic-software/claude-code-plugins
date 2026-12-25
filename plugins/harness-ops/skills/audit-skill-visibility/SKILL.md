---
description: "Audit which skills the model can see, which are starved or dropped, and whether skill listing is over budget. When built-in skill-doctor resolves in this session, prefer it for cost; this skill for unseen skills. Use when 'audit skill visibility', 'which skills are starved', 'is my skill listing over budget', or why Claude never suggests a skill."
argument-hint: "[--unattended] [--installed [dir]] [--plugins-root <dir>] [--render markdown|json]"
user-invocable: true
shell: bash
disable-model-invocation: false
metadata:
  workflow-stage: operator
  summary: Which skills the model can actually see, which are starved, and which are unobservable
  cadence: weekly
---

# Audit skill visibility

## Run-start suggestion

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The personal `<home>/harness-ops.local.yaml` value.
2. The team `<home>/harness-ops.yaml` value.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, `docs/conventions` on exit 1; on any other exit skip both files, as `${CLAUDE_PLUGIN_ROOT}/scripts/registry-dir.mjs` does. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the sentence below and write nothing in its place, not even a note that it was skipped or why.

Relay the sentence below to the user and do not run `/skill-doctor` yourself: it is the user's command to type (what it reports: [find unused skills](https://code.claude.com/docs/en/skills#find-unused-skills)).

If /skill-doctor is available in your session (gate basis: **Boundary, the bundled `doctor` skill and `/skill-doctor`** below) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run it for the one-shot unused-versus-context-cost report when that is the whole ask.

**Arguments.** `[--unattended] [--installed [dir]] [--plugins-root <dir>] [--render markdown|json]`. Strip `--unattended` anywhere in arguments before parsing the rest: never pass it to the engine or read it as a root path; under `--unattended` omit both suggestions. The bare word `unattended` is neither this flag nor a path: stop and name `--unattended`. Full flags: `[--context-window <tokens>] [--bytes-per-token 3|4] [--budget-fraction <f>] [--max-desc-chars <n>] [--listing-capture <transcript.jsonl>] [--now <RFC3339>] [--fixture <path>]`.

## Purpose

Determine which skills the model can see, which are starved by listing-budget overflow, which are genuinely unwanted, and which are unobservable.

- **Plugin skills ignore `skillOverrides`.** Plugin skills are governed by `enabledPlugins` alone (an absent key does not load a plugin; for installed plugins missing an `enabledPlugins` entry, `defaultEnabled` is ignored per [reference/installed-fleet.md](reference/installed-fleet.md), 2.1.280 probe, where docs disagree); `skillOverrides` applies only to non-plugin skills (`--installed`). For `skillOverrides`: binary reading Claude Code 2.1.283 (As of: 2026-09-27; recheck if a release note says plugin skills honor `skillOverrides`); pointer: [skills: override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings). Dead `skillOverrides` entries are audited by `harness-config:audit`.
- **Listing budget & drop order.** Budget = `window x bytes-per-token x skillListingBudgetFraction` (defaults live: [skillListingBudgetFraction](https://code.claude.com/docs/en/settings-reference#skilllistingbudgetfraction), [skillListingMaxDescChars](https://code.claude.com/docs/en/settings-reference#skilllistingmaxdescchars)). On overflow, names survive while descriptions drop **lowest-score-first** (decay-weighted, first-fit; zero-usage skills lose descriptions and stay at zero). The docs ([skill descriptions are cut short](https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short)) and binary disagree on drop order; use the binary order in [reference/listing-scorer.md](reference/listing-scorer.md). Never resolve the session's model from disk: unpinned, report a 4-row band (`200k/4`, `200k/3`, `1M/4`, `1M/3`). Pin both model-side inputs (`--context-window`, `--bytes-per-token`) to collapse to a single row; under `budget_basis: band`, top-level numbers are null and per-row verdicts live in `by_band`.

## The refusal that defines this skill

A usage history younger than the requested window cannot distinguish "never invoked" from "never observed". The engine computes `observed_horizon`, clamps windows to it, and routes unsupported claims to `withheld` with reason. **Always report declined verdicts; never omit them or "fix" a `not-observable` fixture.**

## Run it

Collects live by default (Python 3.11+ stdlib only): usage from `~/.claude.json` (`--claude-json`), fleet denominator from `./plugins` (exits non-zero with `no skills found` elsewhere unless `--plugins-root <dir>` or `--installed` is passed).

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-skill-visibility/scripts/audit_skill_visibility.py" [--plugins-root <dir>]
```

- **Installed fleet:** read [`${CLAUDE_SKILL_DIR}/reference/installed-fleet.md`](reference/installed-fleet.md) (`<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}`, `<plugin-data>` = `${CLAUDE_PLUGIN_DATA}`, `<sources-file>` = `${user_config.transcript_sources_file}`).
- **Fixture replay:** `--fixture <bundle.json>` reproduces recorded state without live collection.

### Listing budget inputs & coverage

- `skillListingBudgetFraction` / `skillListingMaxDescChars`: merged across user, project (`CLAUDE_PROJECT_DIR` or cwd), local, `--settings` flag (always reported **unread**, never absent), and managed policy (`lib/managed-scope.sh`, reported **unreadable** if it fails), per [settings: settings precedence](https://code.claude.com/docs/en/settings#settings-precedence). Pin with `--budget-fraction` / `--max-desc-chars`.
- Env overrides: `SLASH_COMMAND_TOOL_CHAR_BUDGET` replaces the formula (`budget_basis: env-override`); `CLAUDE_CODE_DISABLE_1M_CONTEXT` collapses to 200k; `CLAUDE_CODE_MAX_CONTEXT_TOKENS` applies with `DISABLE_COMPACT` on recognized model IDs ([which IDs it applies to](https://code.claude.com/docs/en/model-config#which-ids-claude_code_max_context_tokens-applies-to); pin gateway aliases via `--context-window`). Live env docs: [environment variables](https://code.claude.com/docs/en/env-vars#variables).
- Whole rendered listing = `- <name>: <description>` (or `- <name>`). `demand_chars` = competing descriptions; `floor_chars` = names + exempt entries + separators; `listing_chars` = full rendering; `overflow_chars` = excess over budget.
- Disk enumeration covers plugin skills/commands/workflows (and with `--installed`: `~/.claude/skills`, ancestor `.claude/skills`, synced skills; personal shadows project per [skills: resolve skills that share a name](https://code.claude.com/docs/en/skills#resolve-skills-that-share-a-name)). Built-in/bundled skills ([bundled skills](https://code.claude.com/docs/en/skills#bundled-skills)) are not read from disk: without `--listing-capture <transcript.jsonl>`, `coverage` is `enumerated-only` and fitting rows report `fit-unconfirmed`, never `listing-fits` (`overflowing` needs no capture). With `--listing-capture`, uncounted entries are charged; `not_in_fleet` qualified entries stay uncounted and yield `overflow-unconfirmed`; `not_in_capture` / `longer_in_capture` keep `fit-unconfirmed`; `disagrees` flags `listing-fits` when the session shed descriptions; unrecognized format reports `not-read` ([listing-scorer.md](reference/listing-scorer.md#the-transcript-listing-record)).
- **Main session only.** A verdict applies to the main session window; a subagent gets its own (often smaller) context window and can shed/truncate descriptions where the main session fits.

### Skill usage: OTEL, else transcripts

`scripts/skill-events.sh` emits JSONL skill invocations from OTEL `skill_activated` (hot+cold, needs `duckdb`, `T-full` tier; requires `OTEL_LOG_TOOL_DETAILS=1` or plugin names are withheld placeholders; pointer: [monitoring: skill activated event](https://code.claude.com/docs/en/monitoring-usage#skill-activated-event)), falling back to session transcripts (`T-local` tier). Report the source printed on stderr.

From v2.1.352, `OTEL_LOG_TOOL_NAMES` also logs skill/plugin names without inputs.

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-skill-visibility/scripts/skill-events.sh" \
  | python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-skill-visibility/scripts/audit_skill_visibility.py" --skill-events -
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-skill-visibility/scripts/skill-events.sh" \
  | bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-skill-visibility/scripts/skill-pair-cooccurrence.sh" --events - --pair <caller>,<callee>
```

Pair co-occurrence flags (co-occurrence, never attribution): [reference/pair-cooccurrence.md](reference/pair-cooccurrence.md).

## Reading the output

Three independent fields per skill:

- **`observation`**: `active` · `cooling` · `dormant` · `no-observation-in-horizon` · `not-observable` (default when horizon is insufficient; never means unused).
- **`reachability`** (unofficial provenance-tagged catalogue, never present as official docs): `model-reachable` (only starvation candidate when unobserved) · `user-only` · `hidden` (`enabledPlugins: false`) · `not-enabled` (installed, absent from `enabledPlugins`, never loads regardless of `defaultEnabled`) · `misconfigured` (fix-me, never a removal candidate) · `unknown` (unparsable settings) · `not-assessed` (checkout mode). Non-loading plugins settle to `hidden`/`not-enabled` regardless of frontmatter.
- **`starvation.verdict`**: `likely-starved` · `likely-retained` · `listing-fits` · `fit-unconfirmed` · `withheld` · `not-assessable` · `band-dependent`. All-zero scores on an overflowing listing report run-level `withheld` (`reason: "unscored"`, still reporting `starved_count`) so catalog position is not sold as preference; `overflow-unconfirmed` withholds with `reason: "capture-mismatch"`.
- **`not-assessable` eligibility**: `exempt-bundled` (keeps description in floor), `exempt-user-only`, `exempt-name-only` (listed name-only), `exempt-hidden` (settled `hidden`/`not-enabled` or `off` override; `not-assessed`/`unknown` still compete).
- Markdown caps tables at 10 rows + remainder count: hidden plugins with scope file, never-enabled count line (naming unread non-flag scopes), misconfigured skills with remedies, 10 longest competing descriptions (`description_chars` vs capped `demand_chars`, labeled as length, not starvation rank), and evidence-only Next actions pointing at the effective budget control.

## Counting rules that are not obvious

- **Never sum sources.** Native counters and OTEL/transcript skill events record the same invocation: take **MAX across sources at an instant**, while keeping two same-instant events from one source as two invocations. OTEL and native counts legitimately diverge ([reference/usage-counters.md](reference/usage-counters.md#skillusage-machine-global-per-skill)).
- **`pluginUsage` is not a skill signal** (nor are hook fire counts directly comparable to skill invocations, since hooks fire on every event/dispatch and inflate counts): read [reference/usage-counters.md](reference/usage-counters.md#pluginusage-machine-global-per-plugin) before explaining `pluginUsage`.
- **Ambiguous attribution is withheld, not guessed**: same-named plugins across marketplaces -> `ambiguous-attribution`; bare `<leaf>` keys attribute only when one skill owns that leaf.
- **Starvation is decay-weighted, not raw counts** (`score_basis: "unscored"` when nothing survives): see [reference/listing-scorer.md](reference/listing-scorer.md).

## What this skill does not do

| Question | Owner |
|---|---|
| Why is my fleet unused, starved, unwanted, or unobserved? Skill pair co-occurrence? | **this skill** (`scripts/skill-pair-cooccurrence.sh` for co-occurrence, [reference/pair-cooccurrence.md](reference/pair-cooccurrence.md)) |
| Unused skills vs context cost right now? | Built-in `/skill-doctor` or bundled `/doctor` when resolving |
| Authored repo listing over budget? | `skill-quality`'s `check-listing-budget.sh` |
| Installed and invocable surfaces? | `/harness-ops:inventory` |
| Telemetry pipeline health? | `/harness-ops:observability` |

Read-only: never disables, deletes, or edits a skill, and never recommends deleting `misconfigured` skills.

## Boundary, the bundled `doctor` skill and `/skill-doctor`

- **`doctor` (bundled skill)**: checkup that can offer to disable components ([skills: check your setup with /doctor](https://code.claude.com/docs/en/skills#check-your-setup-with-%2Fdoctor)).
- **`/skill-doctor` (built-in command)**: unused-skills vs context-cost report ([skills: find unused skills](https://code.claude.com/docs/en/skills#find-unused-skills)).
- **This skill**: read-only horizon-clamped visibility, starvation, and co-occurrence audit.

**Routing.** Run-start suggestion offers `/skill-doctor`; run-end suggestion offers `/doctor`. Prefer this skill for young usage histories, separating starved from unwanted, or pair co-occurrence.
**Mutation gate.** Never chain into a `doctor` disable; report classifications and let the user act.
**Availability is never assumed.** Records live in [reference/bundled-doctor.md](reference/bundled-doctor.md).

## Run-end suggestion

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The personal `<home>/harness-ops.local.yaml` value.
2. The team `<home>/harness-ops.yaml` value.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, `docs/conventions` on exit 1; on any other exit skip both files, as `${CLAUDE_PLUGIN_ROOT}/scripts/registry-dir.mjs` does. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the sentence below and write nothing in its place, not even a note that it was skipped or why.

Relay the sentence below to the user and do not run `/doctor` yourself: it is reserved for the person to run.

If /doctor is available in your session (gate basis: **Boundary, the bundled `doctor` skill and `/skill-doctor`** above) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run it for the bundled checkup's unused-components pass when you want fixes offered in place.

**`--unattended`:** omit both suggestions, write `Withheld suggestion (unattended): /skill-doctor` and `Withheld suggestion (unattended): /doctor` in the output, and run neither.

## Related

- Authored repo listing budget and structure: /skill-quality:check.
- Installed and invocable capabilities: /harness-ops:inventory.
- Telemetry pipeline health: /harness-ops:observability.
- Dead skillOverrides settings entries: /harness-config:audit.

## Gotchas

- **Short horizons are normal**: fresh installs and cloud containers yield `withheld`/`not-observable`, never "cold".
- **Report OTEL-versus-native divergence as found**, and list `misconfigured` skills without recommending their removal.
