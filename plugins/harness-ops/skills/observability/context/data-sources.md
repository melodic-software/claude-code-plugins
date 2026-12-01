# `/harness-ops:observability` data sources: ccusage, the session report, transcripts

## Contents

- [Setup: common variables](#setup-common-variables)
- [1. ccusage: token + cost](#1-ccusage-token--cost)
- [2. Hook latency](#2-hook-latency)
- [2.5 Per-session report (`session` and `session:<id>` scopes)](#25-per-session-report-session-and-sessionid-scopes)
- [3. Tool call decisions: which calls were denied, and why](#3-tool-call-decisions-which-calls-were-denied-and-why)
- [4.5 Hallucination-guard catches (`cli-flag-verify`)](#45-hallucination-guard-catches-cli-flag-verify)
- [5. Drift candidates (rules-vs-code mismatches)](#5-drift-candidates-rules-vs-code-mismatches)
- [6. Calibration signal: dismissed observations](#6-calibration-signal-dismissed-observations)
- [7. Git + GH activity (context for severity)](#7-git--gh-activity-context-for-severity)
- [Performance](#performance)
- [Cross-references](#cross-references)

Queries and CLI invocations for **ccusage**, the **per-session report** and **session
transcripts**. OTEL store (DuckDB) and Aspire in general: [read-routing.md](read-routing.md) +
[otel-queries.md](otel-queries.md).

## Setup: common variables

```bash
REPO_ROOT=$(git rev-parse --show-toplevel)
case "$SCOPE" in
  session | session:*) SINCE_ISO="" ;;
  day) SINCE_ISO=$(date -u -d "1 day ago" +%Y-%m-%dT%H:%M:%SZ) ;;
  week) SINCE_ISO=$(date -u -d "7 days ago" +%Y-%m-%dT%H:%M:%SZ) ;;
  month) SINCE_ISO=$(date -u -d "30 days ago" +%Y-%m-%dT%H:%M:%SZ) ;;
  since:*) SINCE_ISO="${SCOPE#since:}T00:00:00Z" ;;
  all) SINCE_ISO="1970-01-01T00:00:00Z" ;;
esac
```

Cross-platform: `date -u -d "..."` is GNU. macOS BSD date has no `-d`: replace `-d "1 day ago"`,
`-d "7 days ago"` and `-d "30 days ago"` with `-v-1d`, `-v-7d` and `-v-30d`.

A session's transcript is `<config dir>/projects/<project>/<session_id>.jsonl`, where the config
directory is `$CLAUDE_CONFIG_DIR`, else `~/.claude`:

```bash
TRANSCRIPT=$(find "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects" -maxdepth 2 -name "<session_id>.jsonl" -print -quit)
```

## 1. ccusage: token + cost

**Preferred path: MCP** (no shell-out per call). This skill reads the ccusage
MCP server's per-day, per-session and 5-hour block reports. Its tool names, arguments and
return shapes are read live from the server's own tool listing in the session,
not from this file: ccusage publishes no MCP reference page
(`ccusage.com/guide/mcp-server` returned 404).

**Fallback path: CLI** when the ccusage MCP server is not configured.

```bash
if command -v npx >/dev/null 2>&1; then
  CCUSAGE_JSON=$(MSYS_NO_PATHCONV=1 npx -y ccusage daily --json --since "${SINCE_ISO%%T*}" 2>/dev/null)
fi
```

**Per-model breakdown:**

```bash
echo "$CCUSAGE_JSON" \
  | jq -r '.daily[] | .modelBreakdowns[] | [.modelName, .inputTokens, .outputTokens, .cost] | @tsv' \
  | awk -F'\t' '{ in_t[$1]+=$2; out_t[$1]+=$3; cost[$1]+=$4 }
                END { for (m in cost) printf "%-30s in=%d out=%d $%.2f\n", m, in_t[m], out_t[m], cost[m] }'
```

**5-hour block utilization** (matches statusline's `rate_limits.five_hour`):

```bash
# call the ccusage MCP server's blocks tool, named in its tool listing
# Or:
npx -y ccusage blocks --json | jq '.blocks[] | select(.isActive==true) | {start: .startTime, tokens: .totalTokens, projectedTokens: .projection.totalTokens}'
```

Empty / missing: emit `"ccusage not installed: npm install -g ccusage or wire MCP"` warning; skip section.

## 2. Hook latency

Per event, from OTEL: the `latency` action reads `hook_execution_complete` in the hot store and
prints p50/p95 per lane and hook event against its budgets (`scripts/hook-latency.sh --help`).
OTEL holds one total per event firing, not one row per hook.

Per hook, from transcripts: the `hooks` action reads the timing records the harness writes into
the transcripts it is given, complete for Stop and sampled for other events
(`scripts/hook-transcript-timing.sh --help`). Hand it this project's transcripts in the window.
The project's folder under `projects/` is its path with every character other than a letter or
digit replaced by `-` (`/srv/repo` is `-srv-repo`); the reader holds every record of its
input in memory, so never hand it every project's transcripts:

```bash
find "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/<project folder>" -maxdepth 1 -name '*.jsonl' -newermt "$SINCE_ISO" \
  -exec bash "<skill-dir>/scripts/hook-transcript-timing.sh" {} +
```

**Flag rules:**

- HIGH severity: an event's p95 over 3000 ms (this report's own 3000 ms threshold), or a hook's
  median over 3000 ms
- MEDIUM: over 1000 ms but at most 3000
- INFO: distribution table

Empty: `"no hook timing: no OTEL hook_execution_complete rows and no transcript hook records in the window"`.

## 2.5 Per-session report (`session` and `session:<id>` scopes)

`session` is this session's id, which the skill body prints as "This session"; `session:<id>`
names another. Every block below comes from one DuckDB run over the hot OTEL store, filtered to
that `session.id`:

```bash
CC_OTEL_STORE="<skill-dir>/.no-store" duckdb -list -separator $'\t' \
  -init "<skill-dir>/otel/cc-otel.sql" \
  -cmd "SET VARIABLE src = '<store>/cc-logs.json'; SET VARIABLE sid = '<session_id>';" \
  -f "<skill-dir>/otel/session-report.sql"
```

`<store>` is `$CC_OTEL_STORE`, else `<repo>/.claude/observability/otel`. Setting `CC_OTEL_STORE`
to an absent directory for the run keeps the init file's views from reading the store a second
time. Validate `<session_id>` against `^[A-Za-z0-9._-]+$` before it enters the command.

Each output row starts with its section:

| Section | What it holds |
|---|---|
| `events` | event count per event name: the session's shape |
| `hooks` | per hook event: firings, p50, max and total ms of `hook_execution_complete` |
| `refused` | `tool_decision` rejects in order, with the decision source bucket |
| `failed` | `tool_result` rows with `success` false, with the error type |
| `skills` | `skill_activated` in order, with its `invocation_trigger` |
| `api_errors` | `api_error` rows |

Per-hook timing for the session comes from its transcript: run the `hooks` action on
`$TRANSCRIPT` (Setup above). With no OTEL store, or no rows for the id, the transcript is the
whole source: the `hooks` action for timing, and say in the report that the other sections have
no data on this lane.

- **Pointer**: when stating an event's attributes or what a value means, fetch
  [monitoring: events](https://code.claude.com/docs/en/monitoring-usage#events) live.

## 3. Tool call decisions: which calls were denied, and why

**Not in session transcripts.** The store ingests the OTEL tool decision
and tool result events, stored as `event_name='tool_decision'` and `event_name='tool_result'`
in the DuckDB store. Query the OTEL store. Do not grep `history.jsonl`, session JSON, or
`~/.claude/sessions/*.json`.

**What it answers:** for each tool invocation, the outcome and the bucket of mechanism that
drove it, in the promoted `decision` and `source` columns. The DuckDB projection
(`cc-otel.sql`) coalesces each event's decision-source attribute into `source`.

- **Pointer**: when stating an event's attributes, their values, or what a `source` bucket
  covers, fetch [monitoring: tool decision event](https://code.claude.com/docs/en/monitoring-usage#tool-decision-event)
  and [monitoring: tool result event](https://code.claude.com/docs/en/monitoring-usage#tool-result-event)
  live.

**Attribution caveat:** a bucket spans many mechanisms, so a reject count in one bucket is an
**upper bound** on deny-rule firings and cannot be pinned to an individual rule. Per-rule
attribution is upstream.

DuckDB queries: [otel-queries.md](otel-queries.md) § "Tool decisions".

## 4.5 Hallucination-guard catches (`cli-flag-verify`)

guardrails runs `cli-flag-verify` in the pre-PR check `/source-control:pull-request` runs, through
`plugins/guardrails/git-hooks/reference-verify.sh`, not after each Write or Edit:
`plugins/guardrails/hooks/hooks.json` registers no `cli-flag-verify` hook. That check writes no
Claude Code hook event, so no telemetry holds catches to count. Report the section as
`not collected: cli-flag-verify runs in guardrails' reference-verify pre-PR check`, and
never read an empty count as a clean verifier.

## 5. Drift candidates (rules-vs-code mismatches)

Initial scope: the consumer project's `.claude/rules/*.md` (when present) cite paths/symbols that don't exist.

```bash
# Extract code-fenced and inline-code paths from rules
grep -oE '`[a-zA-Z0-9_./-]+\.(cs|sh|ts|py|md|json)`' .claude/rules/*.md \
  | sed -E 's/.*`([^`]+)`.*/\1/' \
  | sort -u \
  | while read -r path; do
      if ! git -C "$REPO_ROOT" ls-files --error-unmatch "$path" >/dev/null 2>&1; then
        echo "DRIFT: $path cited but not tracked"
      fi
    done
```

Function and symbol references are out of scope; the check covers file paths only.

## 6. Calibration signal: dismissed observations

If the consumer project has a rule that surfaces side observations, user dismissals are signal that its noise threshold needs tightening. Source: `~/.claude/projects/<slug>/memory/feedback_*.md` lines mentioning "side observation" / "noticed" / "mentioned".

```bash
PROJECT_SLUG=$(echo "$REPO_ROOT" | sed 's|[/:]|-|g; s|^-||')
grep -l -i "side observation\|surfaced\|dismissed" \
  ~/.claude/projects/"$PROJECT_SLUG"/memory/feedback_*.md 2>/dev/null \
  | wc -l
```

INFO bucket only, not actionable per-run.

## 7. Git + GH activity (context for severity)

```bash
git -C "$REPO_ROOT" log --since="$SINCE_ISO" --pretty=tformat:'%h %s' | wc -l
gh pr list --state all --search "created:>=${SINCE_ISO%%T*}" --json number,title,state \
  | jq 'length'
```

Used to anchor "X commits in Y window" trend lines, not for severity.

## Performance

The queries run comfortably on a store of ordinary size, and the skill caps its own total runtime on a warm filesystem. A ccusage MCP call adds noticeably more latency than a local query, so use it on demand and never poll it. Measure the store before assuming a query is cheap rather than reading a threshold from here.

## Cross-references

- Per-session SQL: [../otel/session-report.sql](../otel/session-report.sql)
- CI lane legs (the lane transcript sink's `metrics.jsonl` and `outcomes.jsonl`) read through DuckDB, not jq: `lane_runs` and `lane_outcomes` in [../otel/lane-runs.sql](../otel/lane-runs.sql), routed in [read-routing.md](read-routing.md)
- Privacy filter applied at output time: [privacy.md](privacy.md)
- Output template: [output-format.md](output-format.md)
