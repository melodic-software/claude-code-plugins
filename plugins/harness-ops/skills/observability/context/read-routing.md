# Read routing: which source for which question

Operator setup (install, env, retention): [operator-setup.md](operator-setup.md). Pipeline:
[otel-pipeline.md](otel-pipeline.md). Queries: [otel-queries.md](otel-queries.md).

Batch reports: this skill's scope actions. Product bugs: `/harness-ops:known-issues`.

**CC** = Claude Code CLI (not .NET app OTEL). Full naming table: [operator-setup.md](operator-setup.md) <!-- portability-ok: R6 mechanism disambiguation - Claude Code CLI vs app OTEL -->
"Naming".

## Three layers (do not conflate)

| Layer | What it captures | Persistent? |
|---|---|---|
| **OTEL → DuckDB store** | CC CLI logs, metrics, traces (spans) | Yes, hot NDJSON + cold Parquet |
| **OTEL → Aspire dashboard** | CC logs, metrics, traces (live in-memory) | **No**, restart drops history |
| **Session transcripts** | Per-hook timing (complete for Stop, sampled for other events), Skill tool calls, typed slash commands | Yes, `<config dir>/projects/<project>/<session_id>.jsonl`, under Claude Code's own transcript retention |

```text
CC CLI ── OTLP :4318 ──▶ Collector ──┬── file ──▶ DuckDB (cc_logs, cc_metrics, cc_spans)  ← SSOT
                                     └── gRPC ──▶ Aspire :18888 (all 3 signals, optional UI)

CC CLI ──▶ <config dir>/projects/<project>/<session_id>.jsonl  (every session, every lane)
```

Transcripts are the fallback on a lane that exports no OTEL: every session writes one, with nothing
turned on beforehand.

- **Pointer**: for how long transcripts are kept, fetch
  [settings: cleanupPeriodDays](https://code.claude.com/docs/en/settings-reference#cleanupperioddays)
  live.

## Quick routing: "I need to know X"

| Question | Best path | Detail |
|---|---|---|
| Token and cost totals, by model and effort | `scripts/usage-tables.sh` (OTEL store, both tiers); ccusage when it exits 2 or 3 | [output-format.md](output-format.md) "Rendering rules" |
| 5-hour billing blocks | ccusage MCP or CLI | [data-sources.md](data-sources.md) §1 |
| Hook p95 latency per event | DuckDB `hook_execution_complete` (`latency` action) | [data-sources.md](data-sources.md) §2 |
| Per-hook duration | session transcripts (`hooks` action), complete for Stop, sampled otherwise | [data-sources.md](data-sources.md) §2 |
| What one session did: hook totals, refusals, failures, skills, API errors | DuckDB `cc_logs` filtered to `session_id` (`session` / `session:<id>` scope); its transcript where no OTEL is exported | [data-sources.md](data-sources.md) §2.5 |
| Why most installed skills never get used, whether starved by the listing budget, unreachable, or simply unobserved | `/harness-ops:audit-skill-visibility` | That skill owns interpretation of skill usage (OTEL `skill_activated`, else transcripts); this skill owns the OTEL pipeline and retention |
| Tool latency, API errors (historical) | DuckDB `cc_logs` | [otel-queries.md](otel-queries.md) |
| Refusals by category (`stop_details.category`) | Session transcripts through DuckDB; OTEL `api_refusal` for fallback hops and lanes without transcripts | [otel-queries.md](otel-queries.md) |
| Token and cost attribution per session (`compare`) and work item (`items`, tokens only); CI lane leg cost is the `lane_runs` row below | DuckDB `cc_metrics` | [otel-queries.md](otel-queries.md) |
| Cache health, is prompt caching working | `scripts/usage-tables.sh`, second table | [output-format.md](output-format.md) |
| Likely cause of the latest prompt-cache miss in this Claude Code session | `/usage` (the Prompt cache line names a likely cause) and the status line `prompt_cache.last_miss_cause`. Its version floor, cause names and null cases are read live. **Pointer:** [statusline: last miss cause](https://code.claude.com/docs/en/statusline#last-miss-cause) and [prompt caching](https://code.claude.com/docs/en/prompt-caching). **As of:** 2026-11-10. **Recheck:** either page drops `last_miss_cause` | This row. DuckDB ratios do not name a cause |
| Cache health for an API application's own traffic (not a Claude Code session) | Out of scope here: the platform's cache diagnostics API (beta) reports per-request miss reasons (`messages_changed`, `system_changed`, `tools_changed`, `model_changed`); resolve it from `platform.claude.com/docs/en/build-with-claude/cache-diagnostics` (verified 2026-09-09; recheck on that page changing) | This skill reads local Claude Code telemetry only |
| Trace span tree | DuckDB `cc_spans` | [otel-queries.md](otel-queries.md) |
| Trace summary (duration, span count) | DuckDB `cc_traces` | [otel-queries.md](otel-queries.md) |
| Prompt/API bodies (recent hot window) | DuckDB `cc_logs` | Bodies age at `CC_OTEL_BODY_RETENTION_DAYS` (default 2) |
| Months-long structure trends | `cc_*_cold()` macros | [otel-queries.md](otel-queries.md) |
| CI lane legs: tokens, cache tokens, cost estimate, failure class, per run attempt | DuckDB `lane_runs` joined to `lane_outcomes` on `trace_id` ([`otel/lane-runs.sql`](../otel/lane-runs.sql)), over the sink the claude-code-plugins `scripts/lane-transcripts/` puller fills. The cost is the CLI's estimate: [track your costs](https://code.claude.com/docs/en/costs#track-your-costs) | [otel-queries.md](otel-queries.md) |
| Live telemetry UI while session runs | Aspire HTTP or CLI (`--limit`) | [otel-queries.md](otel-queries.md) |

**Default:** DuckDB first. Aspire optional for live tail only.

## Signal × time (OTEL)

| Signal | Historical (DuckDB) | Live (Aspire) |
|---|---|---|
| Logs | `cc_logs`, `cc_logs_cold()` | forwarded (in-memory window) |
| Metrics | `cc_metrics`, `cc_metrics_cold()` | forwarded (in-memory window) |
| Traces | `cc_spans`, `cc_spans_cold()`, `cc_traces` | forwarded (in-memory window) |

## Token-efficient read rules

1. Never dump raw OTLP JSON or full `body` / `user_prompt` unless the task requires verbatim content.
2. DuckDB for historical reads: project columns, filter, `LIMIT`.
3. Cold tier for multi-week trends, since hot NDJSON full scans can take tens of seconds.
4. Aspire: always `--limit`; avoid `--follow` unless streaming is the goal.
5. Scope by `session_id`, `trace_id`, or time, since one Collector file serves all worktrees.
6. Every dollar figure, from either source, is a list-price estimate, not a bill.

## Retention

Retention knobs and their defaults are defined once in
[operator-setup-retention.md](operator-setup-retention.md#retention-knobs); full prune
mechanics in the same file, "Pruning the store (retention): two tiers". (Aspire holds
telemetry in RAM only, so restart to reclaim.)

## Anti-patterns

| Do not | Do instead |
|---|---|
| Use Aspire as historical SSOT | DuckDB hot + cold |
| Pull metrics or logs from Aspire | `cc_metrics` / `cc_logs` |
| `Read` whole `cc-*.json` files | DuckDB with `LIMIT` |
| Use SDK-path traces for full span tree | Direct CLI (see the issue note below) |

On the last row: `anthropics/claude-code#53954` reports that in streaming mode the enhanced-telemetry
beta emits `claude_code.llm_request` only, with the interaction, tool, and tool-execution spans
missing. The issue is closed as not planned, so the direct-CLI path stays the one that yields a
full span tree. Basis: `gh api repos/anthropics/claude-code/issues/53954`. Recheck when the issue
reopens or closes as completed, or when a run on this machine returns interaction spans from the
SDK path; route the recheck through `/harness-ops:known-issues check-all`.

## Distinction from `/harness-ops:known-issues`

| Surface | Scope |
|---|---|
| **`/harness-ops:observability`** | **Your** telemetry: hooks, OTEL store, collector, dashboard, ccusage, trends |
| **`/harness-ops:known-issues`** | **Anthropic product** bugs: GitHub issue registry, health checks, workarounds |

CC behaving unexpectedly → invoke `/harness-ops:known-issues search <feature>` via the Skill tool. Reading what CC emitted → this file.
