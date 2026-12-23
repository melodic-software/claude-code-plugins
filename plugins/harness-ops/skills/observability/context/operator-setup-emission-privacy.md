# Operator setup: emission + privacy

Parent: [`operator-setup.md`](operator-setup.md). Retention: [`operator-setup-retention.md`](operator-setup-retention.md).

## Emission profile (where each key lives)

Two homes: each developer's **user scope** (user settings
`~/.claude/settings.json` `env`, or the shell) for every key that turns telemetry on, picks its
destination, or captures content, and the committed project `.claude/settings.json` `env` for
structure-only keys. Health check: if startup or `/status` reports ignored variables, move them
to user scope.

- **Pointer**: when deciding whether a telemetry key may sit in a project or local settings
  file, fetch
  [settings reference: variables Claude Code ignores in env](https://code.claude.com/docs/en/settings-reference#variables-claude-code-ignores-in-env)
  and [monitoring: administrator configuration](https://code.claude.com/docs/en/monitoring-usage#administrator-configuration)
  live.

### Structure-only baseline (user scope, always on)

`CLAUDE_CODE_ENABLE_TELEMETRY`, `OTEL_LOGS_EXPORTER`, `OTEL_METRICS_EXPORTER`,
`OTEL_EXPORTER_OTLP_ENDPOINT`, `OTEL_EXPORTER_OTLP_PROTOCOL` in user settings or the shell.
We treat this baseline as structure-only, with **no** prompt / tool / API-body content. What it
emits, and which identity attributes ride on metrics by default, and which appear only
under OAuth, are read live.

- **Pointer**: when stating which identity attributes are emitted or on by default, fetch
  [monitoring: standard attributes](https://code.claude.com/docs/en/monitoring-usage#standard-attributes)
  and [metrics cardinality control](https://code.claude.com/docs/en/monitoring-usage#metrics-cardinality-control)
  live.

### Traces (user scope)

The span-tracing variables go beside the baseline in user scope. Which variables enable traces,
and what the spans carry, are read live from
[monitoring: traces (beta)](https://code.claude.com/docs/en/monitoring-usage#traces-beta).

### Structure-only keys (committed project `env`)

`OTEL_METRIC_EXPORT_INTERVAL`, `OTEL_METRICS_INCLUDE_VERSION=true` (`app.version` metric
attribute) and `OTEL_METRICS_INCLUDE_REPOSITORY=true` stay in the committed `env` block. We set
the repository key so the store's `vcs_repository_*`, `vcs_owner_name` and `vcs_provider_name`
columns can fill. That these keys still apply from project settings is our
reading: none of them is on the ignored list.

- **Pointer**: when checking which attributes the repository key adds, fetch
  [monitoring: repository attributes](https://code.claude.com/docs/en/monitoring-usage#repository-attributes)
  live.
- **As of**: 2026-10-10
- **Recheck trigger**: the ignored-variables list gains an interval or `OTEL_METRICS_INCLUDE_*`
  key, or the repository-attributes section changes.

### Content-capture keys (contributor opt-in, user scope)

The four content keys are **contributor-scoped**. They put real conversation content in the
store (CWE-532/359), so each developer who wants them sets them in user scope, never in a
committed file. To capture one project only, export them in the shell that launches it.

| Key | Effect |
|---|---|
| `OTEL_LOG_USER_PROMPTS=1` | see the pointer below |
| `OTEL_LOG_TOOL_DETAILS=1` | see the pointer below; needed in user scope for the `vcs_ref_head_*` columns |
| `OTEL_LOG_TOOL_CONTENT=1` | see the pointer below |
| `OTEL_LOG_RAW_API_BODIES=1` | see the pointer below |

- **Pointer**: when stating what each content key adds or what it requires, fetch
  [Agent SDK observability: control sensitive data in exports](https://code.claude.com/docs/en/agent-sdk/observability#control-sensitive-data-in-exports)
  live, including any requirement one key has on another setting.
- **As of**: 2026-10-18
- **Recheck trigger**: that section renames a content variable, changes what one adds or requires,
  or adds a fifth.

Exact flag names, accepted values, redaction and truncation limits: [monitoring: common
configuration variables](https://code.claude.com/docs/en/monitoring-usage#common-configuration-variables).

- **Pointer**: when checking what `OTEL_LOG_TOOL_DETAILS` adds, fetch
  [monitoring: cost counter](https://code.claude.com/docs/en/monitoring-usage#cost-counter) and
  [monitoring: tool result event](https://code.claude.com/docs/en/monitoring-usage#tool-result-event)
  live.

- `OTEL_LOG_RAW_API_BODIES` modes are in the common configuration variables page linked above.
  Gitignore any directory its on-disk mode writes, **too**.
- **Traces** persist to `cc-traces.json` (query via `cc_spans` / `cc_traces`) and optionally
  fan out to the Aspire dashboard for live UI. Historical queries:
  [`otel-queries.md`](otel-queries.md).

## Privacy consequence (read before leaving full capture ON)

With the content-capture keys active, the persistent store (`$CC_OTEL_STORE/cc-logs.json`, or `.claude/observability/otel/cc-logs.json` when `CC_OTEL_STORE` is unset)
holds **real prompt text, tool input/output, and raw API bodies**, the full conversation history,
which can include secrets pasted into prompts. Barriers:

- **Gitignored**: the provisioned store is the absolute `$CC_OTEL_STORE` path; the development
  fallback under `.claude/observability/` is never committed. Verify the fallback:
  `git check-ignore .claude/observability/otel/`.
- **Per-developer-local**: each contributor's store is their own machine only; nothing shared.
- **Not secret-scanned**: the `secret-pattern-detection` hook does not scan Collector-written
  files; gitignore + per-dev + retention is the whole barrier.
- **Retention**: `/harness-ops:observability clean` (or `otel/prune-otel-store.sh` in this skill)
  prunes the store to `CC_OTEL_RETENTION_DAYS` (default 7; `api_*_body` records age out at
  `CC_OTEL_BODY_RETENTION_DAYS`, default 2), bounding the full-capture exposure window. The
  cold Parquet tier drops `api_*_body` rows and scrubs prompts, but by default keeps every other
  captured field (response text, tool payloads, command strings, error text, email, absolute paths) for
  `CC_OTEL_COLD_RETENTION_DAYS` (default 30) more days. Set `CC_OTEL_COLD_KEEP_CONTENT=0` to scrub those
  too ([privacy.md](privacy.md#otel-cold-tier-content-boundary)).
  See [operator-setup-retention.md](operator-setup-retention.md) "Pruning the store (retention): two tiers".

## Reverting to structure-only

Delete the four content-capture keys (the table above) from your user settings `env` or shell
profile. To turn one off for a single project, check the ignored-variables pointer above for
which off values a project or local settings file honors. The user-scope baseline and traces keep emitting, and the committed `settings.json` carries no
content keys to remove.

Start a **new** CC session after a change.
