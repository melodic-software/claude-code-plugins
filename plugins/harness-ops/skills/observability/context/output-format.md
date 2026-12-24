# `/harness-ops:observability` output format

Markdown report. Structured for quick visual scan + machine grep.

## Severity buckets

| Bucket | Rule | Action |
|---|---|---|
| `HIGH` | hook event p95 or hook median > 3s | act this session |
| `MEDIUM` | hook event p95 or hook median in 1-3s; drift candidate (rule cites missing path) | review within sprint |
| `INFO` | trend tables, breakdowns, cost/token totals, calibration counts | reference only |

Severity is computed per finding, not per section. A section with all-INFO findings still renders.

## Skeleton

```markdown
# Claude observability: <SCOPE> (<window>)

Generated: <ISO timestamp>
Repo: <slug> · Branch: <name>

## Summary

- <one-line per HIGH finding, max 5>
- <one-line per MEDIUM finding, max 5>

## Token / cost (last <window>)

| Model | Effort | Input | Output | Cost USD |
|---|---|---:|---:|---:|
| <model> | <effort> | 1.2M | 0.4M | $X.XX |
| <model> | unset | 0.6M | 0.2M | $X.XX |
| **Total** | | **1.8M** | **0.6M** | **$X.XX** |

5-hour blocks (current + prior 3): <inline summary>

Cost USD is a list-rate estimate, not a bill: Claude Code's `claude_code.cost.usage` and ccusage
both price tokens at public per-token list rates, while subscription usage is plan-priced.

## Cache health (last <window>)

| Model | Effort | Cache read | Cache creation | Read : create |
|---|---|---:|---:|---:|
| <model> | <effort> | 8.4M | 0.9M | 9.3:1 |
| <model> | unset | 0.5M | 2.6M | 0.2:1 |
| **Total** | | **8.9M** | **3.5M** | **2.5:1** |

A high read-to-creation ratio means caching is working. Creation staying high turn after turn means
something keeps changing the request prefix. Causes:
<https://code.claude.com/docs/en/prompt-caching#actions-that-invalidate-the-cache>

## Hook latency

Per event (OTEL `hook_execution_complete`, the `latency` action):

| Lane | Event | Fires | p50 ms | p95 ms | Budget | Severity |
|---|---|---:|---:|---:|---:|---|
| windows | Stop | 412 | 180 | 3400 | 2000 | HIGH |

Per hook (transcripts, the `hooks` action; Stop complete, other events sampled):

| Event | Hook | Samples | Median ms | Coverage | Severity |
|---|---|---:|---:|---|---|
| PostToolUse | Formatting shell scripts... | 67 | 120 | sampled | INFO |

## Refusals by category (last <window>)

Source: <transcripts | OTEL>

| Category | Refusals | Note |
|---|---:|---|
| cyber | 2 | |
| cryptanalysis | 0 | |
| … one row per `cc_refusal_categories()` row, in its order … | | |

Fallback hops (retried server-side, not shown): <n | not collected: no OTEL store>.
Query: otel-queries.md § "Refusals by category".

Render every row, zeros included, so the whole union stays visible; render `_no refusals_` only
when every row and the hop count are 0. From transcripts, omit `withheld`. From OTEL, carry the
query's note column and add one line stating which categories Claude Code sends, read at report
time from [monitoring: API refusal event](https://code.claude.com/docs/en/monitoring-usage#api-refusal-event)
(otel-queries.md § "Refusals by category"). Severity INFO; `uncategorized` above 0 is a MEDIUM drift candidate (the recheck
trigger in otel-queries.md).

## Drift candidates

- `MEDIUM` `<rule.md>` cites `<path>`: not tracked in repo
- (or) `No drift detected.`

## Calibration

- `<N>` side observations dismissed (memory feedback signal)
- (or) `No calibration data.`

## Activity context

- Commits: <N> · PRs opened: <N> · merged: <N>

## OTEL store

hot: <bytes> (cc-logs.json, cc-metrics.json, cc-traces.json) · cold: <bytes> (<n> files)
last-prune: <UTC time> (<age>) · prune-task: <state>
```

The last section is the OTEL store lines from the skill body. On Windows, when the store has files,
a `prune-task:` state other than `provisioned` or `missing` is a MEDIUM finding, and so is
`last-prune:never` or an age of 2 days or more; elsewhere the age only says when `clean` last ran.

## Per-session skeleton (`session` and `session:<id>` scopes)

```markdown
# Claude observability: session <first 8 characters of session_id>

Generated: <ISO timestamp>
Repo: <slug> · Branch: <name> · Source: OTEL store (<N> events, <first> → <last>) | transcript only

## Summary

- <one-line per HIGH finding, max 5>
- <one-line per MEDIUM finding, max 5>

## Events

| Event | n |
|---|---:|
| tool_result | 715 |

## Hooks

| Event | Fires | p50 ms | max ms | total ms |
|---|---:|---:|---:|---:|
| PreToolUse | 615 | 70 | 5125 | 67019 |

Per hook, from the transcript (Stop complete, other events sampled):

| Event | Hook | Samples | Median ms | Coverage |
|---|---|---:|---:|---|

## Refused

- `<ts>` `<tool>` (`<source>`)
- (or) `_nothing refused_`

## Failed tool calls

- `<ts>` `<tool>`: `<error type>`
- (or) `_no failed tool calls_`

## Skills

- `<ts>` `<skill>` (`<invocation_trigger>`)
- (or) `_no skill activated_`

## API errors

- `<ts>` `<model>` `<status>` `<error type>`
- (or) `_no API errors_`

## OTEL store

<the OTEL store lines>
```

On a lane with no OTEL export, every section but Hooks renders `_no data: no OTEL store on this
lane; transcript only_`, and Hooks carries the transcript table alone.

## Rendering rules

- **Tables for ≥3 rows**, otherwise inline list
- **Top-N caps** prevent runaway reports: top 10 hooks, top 5 HIGH findings in summary
- **Counts before percents** in summary lines (`12× retries` not `0.85% of events`)
- **Currencies** always 2-decimal, prefixed `$`
- **Durations** ms when < 1000, otherwise `Xs` with one decimal
- **Empty sections** render with `_no data: <reason>_` not omitted (presence-of-section is itself signal)
- **Cache health is reported, never graded.** Upstream documents the read-to-creation direction but
  publishes no threshold, so any HIGH/MEDIUM cutoff would be invented here rather than sourced
- **Token / cost and Cache health are the two tables `scripts/usage-tables.sh` prints, pasted
  unchanged, with its `Source:` line under them.** Run it with `--since "$SINCE_ISO"`. The `all`
  scope covers only what the store still holds, and the `Source:` line gives its first day. When it exits 2 or 3 (no
  store, metrics that are not delta, or a store that starts after the scope does), take Token / cost from ccusage by model with the
  Effort column left out, and render Cache health as no data. The 5-hour blocks always come from ccusage
- **The Token / cost caveat line is fixed copy.** Claude Code documents the same list-rate
  limitation for its own locally computed dollar figures
  (<https://code.claude.com/docs/en/costs.md>)

## Severity coloring (terminal)

When stdout is a TTY, colorize severity tokens:

| Severity | ANSI |
|---|---|
| HIGH | red bold (`\e[1;31m`) |
| MEDIUM | yellow (`\e[33m`) |
| INFO | dim (`\e[2m`) |

Stripped when `--write` (markdown file persists clean).

## `--write` mode

Path: resolve it, do not compose it. Run, in the project being reported on:

```bash
bash "<skill-dir>/scripts/report-path.sh" --mkdir
```

That prints `${CLAUDE_PLUGIN_DATA}/reports/<state-key>/claude-observability-<date>.md` and creates the parent directory. Same content. After write, print that path on stdout (only) for the user to pick up.

`<state-key>` is `<repo-identity>/<worktree-discriminator>` from `lib/state-key.sh`. `${CLAUDE_PLUGIN_DATA}` carries no project segment, so without the key every project sharing a date shares one file. See `SKILL.md` "Reporting scopes" and [`docs/contracts/plugin-data-report-keying/`](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-data-report-keying/README.md).

One file per project per date is the deliberate retention shape: a same-day rerun of the same project replaces its own earlier report. Any `claude-observability-<date>.md` sitting directly under `reports/` is an unkeyed leftover from the older layout. The script names it on stderr: offer it to the operator as a file they may delete, and do not read it.

Reports are working artifacts. Copy one into the consumer project only if it is durably useful (rare).

## What this template intentionally omits

- Recommendations / action items: `/harness-ops:observability` surfaces signals, user decides what to act on
- Per-session token and cost drill-down: the per-session skeleton covers hooks and events; run `scripts/usage-tables.sh --session <id>` for one session's tokens, or the `compare` action for two
- Cross-repo data: out of scope; observability is project-local
