# OTEL store queries: DuckDB and Aspire

Init file: [../otel/cc-otel.sql](../otel/cc-otel.sql). Read routing: [read-routing.md](read-routing.md).

## DuckDB (default for agents)

```bash
duckdb -init <skill-dir>/otel/cc-otel.sql -c "SELECT count(*) FROM cc_logs;"
duckdb -init <skill-dir>/otel/cc-otel.sql -c "SELECT count(*) FROM cc_spans;"
```

### Views

| View / macro | Source file | Use |
|---|---|---|
| `cc_logs` | `cc-logs.json` | Events (tool_result, tool_decision, api_request, hooks, …) |
| `cc_metrics` | `cc-metrics.json` | token.usage, cost.usage, … |
| `cc_spans` | `cc-traces.json` | One row per span |
| `cc_traces` | aggregate over `cc_spans` | One row per trace_id |
| `cc_logs_cold()` | `cold/cc-logs-*.parquet` | Aged structure logs |
| `cc_metrics_cold()` | `cold/cc-metrics-*.parquet` | Aged metrics |
| `cc_spans_cold()` | `cold/cc-traces-*.parquet` | Aged spans |
| `lane_runs` ([../otel/lane-runs.sql](../otel/lane-runs.sql)) | the lane transcript sink's `metrics.jsonl` | One row per CI lane leg: tokens, cache tokens, the CLI's cost estimate, failure class, `trace_id` |
| `lane_outcomes` (same file) | the sink's `outcomes.jsonl` | One row per lane-outcome record; joins `lane_runs` on `trace_id` |

Hot + cold union pattern:

```sql
SELECT event_name, count(*) AS n FROM (
  SELECT event_name FROM cc_logs
  UNION ALL
  SELECT event_name FROM cc_logs_cold()
) GROUP BY 1 ORDER BY n DESC;
```

### Common queries

```sql
-- events by kind, recent session
SELECT event_name, count(*) AS n FROM cc_logs
WHERE session_id = '<id>' GROUP BY 1 ORDER BY n DESC;

-- span tree for a trace
SELECT span_time, span_name, duration_ms, tool_name, parent_span_id
FROM cc_spans WHERE trace_id = '<trace_id>' ORDER BY span_time;

-- token usage by model, effort and kind, latest session. A request that carried no effort
-- level has no `effort` attribute; it groups as `unset`, never dropped.
WITH latest AS (
  SELECT session_id FROM cc_metrics GROUP BY 1 ORDER BY max(event_time) DESC LIMIT 1)
SELECT model, COALESCE(effort, 'unset') AS effort, attr_type, sum(value)::BIGINT AS tokens
FROM cc_metrics JOIN latest USING (session_id)
WHERE metric_name = 'claude_code.token.usage' GROUP BY 1, 2, 3 ORDER BY 1, 2, 3;

-- cache health by model and effort over the requested scope — the grain the report's Cache
-- health section renders. Consume the scope workflow's cutoff (data-sources.md derives SINCE_ISO
-- per scope; `all` maps to epoch so the predicate still holds). For `session` scope, replace the
-- cutoff line with:  AND session_id = '<session_id>'  (the workflow requires the session filter
-- there).
SELECT model, COALESCE(effort, 'unset') AS effort,
       sum(value) FILTER (WHERE attr_type = 'cacheRead')::BIGINT     AS cache_read,
       sum(value) FILTER (WHERE attr_type = 'cacheCreation')::BIGINT AS cache_creation
FROM cc_metrics
WHERE metric_name = 'claude_code.token.usage'
  AND event_time >= TIMESTAMP '<SINCE_ISO>'
GROUP BY 1, 2 ORDER BY cache_creation DESC;

-- tokens and cost by model and effort over the requested scope — the grain of the report's
-- Token / cost table (claude_code.cost.usage is Claude Code's estimate, not a bill)
SELECT model, COALESCE(effort, 'unset') AS effort,
       sum(value) FILTER (WHERE metric_name = 'claude_code.token.usage' AND attr_type = 'input')::BIGINT  AS input,
       sum(value) FILTER (WHERE metric_name = 'claude_code.token.usage' AND attr_type = 'output')::BIGINT AS output,
       sum(value) FILTER (WHERE metric_name = 'claude_code.cost.usage')                                AS cost_usd
FROM cc_metrics
WHERE metric_name IN ('claude_code.token.usage', 'claude_code.cost.usage')
  AND event_time >= TIMESTAMP '<SINCE_ISO>'
GROUP BY 1, 2 ORDER BY 1, 2;
```

Every attribute the monitoring docs list is a typed column on `cc_logs`, `cc_metrics` and
`cc_spans` (`.` in a key becomes `_`: `user.email` is `user_email`); `*_attributes_raw` keeps
every attribute as JSON. A cold file compacted before a column existed reads that column as
NULL, so the union pattern above binds over any mix of old and new cold files.

Hot-tier only, deliberately: the `cc_*_cold()` macros raise an IO error when the cold tier holds
no parquet yet, so the union pattern above is for stores
that have aged, not a safe default. Add the cold half only after confirming `cold/` is populated.

### Tool decisions (`claude_code.tool_decision`)

Event `event_name='tool_decision'` in `cc_logs` / `cc_logs_cold()`. Promoted columns:
`decision`, `source`, `tool_name`, `tool_use_id`, `session_id`, `prompt_id`,
`trace_id`, `span_id`.

**Column mapping:** Claude Code's `tool_decision` event emits the deciding-mechanism
attribute as `source` (see
[monitoring usage: tool decision event](https://code.claude.com/docs/en/monitoring-usage#tool-decision-event)). `tool_result` events use `decision_source` for
the same semantics; `cc-otel.sql` coalesces both into the `source` column.

**Use when:** "which tool calls were denied?", "why was this tool call blocked?", "how many
permission denials this session?"

**Do not:** search session transcripts. They do not carry permission outcomes.

**Attribution caveat:** we treat `source='config'` as covering several deciding mechanisms,
which are read live from the tool decision event pointer above (as of 2026-11-10; recheck when
that event splits `config` into separate values). Counts of `reject`+`config` are an upper bound on config-driven denials, not per-rule
attribution.

```sql
-- rejected tool calls in window (upper bound on config-driven denials)
SELECT event_time, tool_name, tool_use_id, decision, source, session_id
FROM cc_logs
WHERE event_name = 'tool_decision'
  AND decision = 'reject'
  AND event_time >= TIMESTAMP '<SINCE_ISO>'
ORDER BY event_time DESC
LIMIT 50;

-- reject rate by tool and rejecting source: the share of all the tool's decisions that source
-- rejected (rate, not raw volume — high-volume tools can reject more calls yet reject a smaller
-- share). The denominator is every decision on the tool, never one source's own decisions:
-- a source that only ever rejects would otherwise score 1.0.
SELECT tool_name, source, rejects, tool_total, rejects::DOUBLE / tool_total AS reject_rate
FROM (
  SELECT tool_name, source,
         count(*) FILTER (WHERE decision = 'reject') AS rejects,
         sum(count(*)) OVER (PARTITION BY tool_name)::BIGINT AS tool_total
  FROM cc_logs
  WHERE event_name = 'tool_decision'
    AND event_time >= TIMESTAMP '<SINCE_ISO>'
  GROUP BY 1, 2)
WHERE rejects > 0
ORDER BY reject_rate DESC, rejects DESC;

-- config-driven denials for a session (join by tool_use_id to trace spans if needed)
SELECT event_time, tool_name, tool_use_id, source
FROM cc_logs
WHERE event_name = 'tool_decision'
  AND session_id = '<session_id>'
  AND decision = 'reject'
  AND source = 'config'
ORDER BY event_time;
```

For multi-week history, union `cc_logs_cold()` per the hot+cold pattern above.

Join logs to traces via shared `trace_id` / `span_id` on log rows.

## Aspire (optional live telemetry UI)

All three signals forwarded (in-memory window). Resource: `claude-code`.

```bash
curl -s "http://localhost:18888/api/telemetry/resources"
curl -s "http://localhost:18888/api/telemetry/traces?resource=claude-code"
```

Aspire CLI (same API, flattened JSON):

```bash
aspire otel traces claude-code \
  --dashboard-url http://localhost:18888 \
  --format Json --limit 5 --non-interactive --nologo
```

Always cap output. Prefer DuckDB for historical or aggregate questions.

## CC emission reference

Span names, metrics catalog, content-privacy flags:
[Claude Code monitoring docs](https://code.claude.com/docs/en/monitoring-usage).
