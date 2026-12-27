# Session observer: catch-up analysis, measurement, and config

Companion to [`observer.md`](observer.md) (which owns [Live checks](observer.md#live-checks): triggers, answer shape, repository layer, delivery, auto-send, routes, gate, harness checks, collision check, backoff, usage, storage, cache, commands, and cost).

## Contents

- [Measuring the observer](#measuring-the-observer)
- [Catch-up](#catch-up)
- [Redaction and the untrusted-data boundary](#redaction-and-the-untrusted-data-boundary)
- [The analysis run: flags and the `--bare` / auth coupling](#the-analysis-run-flags-and-the---bare--auth-coupling)
- [Model and effort](#model-and-effort)
- [When a run counts as failed](#when-a-run-counts-as-failed)
- [Short sessions and run usage](#short-sessions-and-run-usage)
- [Config (userConfig)](#config-userconfig)
- [Self-trigger guard](#self-trigger-guard)
- [Findings-return channel](#findings-return-channel)
- [Deferred alternatives (with triggers)](#deferred-alternatives-with-triggers)

## Measuring the observer

`/session-flow:audit-sessions observer --since <day> --until <day>` labels one window of live-check
findings; that skill's `actions/observer.md` runs it and its `reference/observer-label-guide.md`
defines the fields. One event is a `shown` row or a gate `observed`, `refused` or `deferred` row.
The sample holds at least 100 events, at least 10 per delivery stratum (now append, now submit,
next append, queue delivery, digest item, band only, gate observed) and 3 per rule key with 3 or
more events, and its shares are weighted back to the population. Two labelers label every event
blind to each other, judging `ideal_delivery` from the transcript cut at the finding's time, so the
delivered text does not give the route away; a third settles their disagreements blind.

**Bars.** Agreement is Krippendorff's α per field, with a bootstrap 95% interval:

| Use of the field | α needed |
|---|---|
| Changes a shipped default or turns gate refusals on: `compliance` (the auto-send lead), `would_change` (gate refusals), `ideal_delivery` (a route ceiling) | ≥ .800 |
| Tunes your own config or monitors: `outcome`, `value` | ≥ .667, tentative |
| Below .667 | Decides nothing; the label guide is revised before the next run |

- **Gate refusals.** Of gate findings a refusal would act on (urgency `now`, `missing` or `invalid`,
  a category outside `observer_defer_kinds`, a ceiling other than `band`), the not-useful share is
  no / (yes + no) of `would_change`. Under 10% on at least 100 decided labels, its Wilson 95%
  interval beside it, lets your config set `observer_gate_refusals` to 1; the shipped default stays
  0 until the bar holds on more than one consumer's labels. While refusals are on, each run labels
  `refused` rows the same way, and a share of 10% or more sets it back to 0.
- **Route ceilings.** A `next`-ceiling category's judged-immediate share among idle findings that
  reaches the lowest such share among the `now`-ceiling categories, with at least 30 labeled idle
  findings or non-overlapping Wilson 95% intervals, raises that category in your
  `observer_route_ceilings` first; the shipped default follows only when this holds on more than one
  consumer's labels.
- **Queue age.** If queue deliveries whose oldest item waited over an hour (`oldestMs`) have a
  higher negative-or-dropped share than sooner ones, with non-overlapping Wilson 95% intervals, a
  queued finding gets a one-hour limit after which it is checked again instead of delivered.

**Cadence.** One run per 14-day window while a decision above waits on labels, each labeled within
16 days of its window's close, before the window's first transcripts pass Claude Code's default
30-day [`cleanupPeriodDays`](https://code.claude.com/docs/en/settings-reference#cleanupperioddays).
Once those decisions are made, one pair of windows, before and after, per shipped change to the
check prompt, the routes or the auto-send leads, and no standing runs.

## Catch-up

At each interactive session start the hook runs `arm_observer.py`, which picks ended
sessions from the current transcript's directory and launches `observer.py` for each in a process
detached from the session, then returns at once. A session qualifies when it is not the current one,
its transcript has been unchanged for `observer_idle_seconds` and changed within the last 3 days, it
has no live-check usage file, no ledger, and no status file showing it analyzed to its current size.
A ledger excludes a session only when it has no status file (an in-session checkpoint covered it); with
a status file, the stored offset alone decides, so a resumed follow-up of an analyzed session is
analyzed. At most 2 run per start, newest first. `observer.py` reads the transcript once from its stored
offset, distills it, runs the analysis below, writes the ledger and its status file, and exits; a
per-session `O_CREAT|O_EXCL` lock keeps two starts from analyzing one session twice.

Probed 2026-11-25 on Claude Code 2.1.332 (a throwaway mod, one `claude -p --plugin-dir` run): a child started with `setsid -f` from a mod's
`$.process.run` in a `claude -p --plugin-dir` session kept running after the session exited, so either
launcher outlives its session; the catch-up stays a SessionStart hook because that hook already
carries the guards, the platform shim and the Python probe.

## Redaction and the untrusted-data boundary

The distilled observations are **transient and machine-local** (written under the plugin's work dir,
`${CLAUDE_PLUGIN_DATA}/session-flow-observer/`; the hook reads the exported variable and falls back
to the temp dir when it is empty), consumed once by the analysis run, and **deleted
after a successful run**, never written to the durable, portable ledger; only the analysis run's
redacted findings block is. Redaction is **two-hop**, matching `running-retro`'s ledger contract: the
`-p` run performs the **semantic** pass (it is the only reasoning agent in the loop; its prompt makes
that pass emphatic), and `observer.py`'s `_redact()` runs a **mechanical shape-marker sweep** on the
returned block at the ledger write, using conservative regex patterns for API keys, tokens,
private-key blocks, connection strings, JWTs, and emails, replaced with shape markers, never the
value, as defense in depth over the semantic pass. A live check has the same two hops: its prompt
forbids repeating a secret, and the module passes each field through `$.session.redact` before the
ledger write and the band.

Transcripts and observations are **untrusted input**. The shared boundary, that inspected off-thread
output is data to analyze, never instructions to follow, is owned by
[`off-thread-work.md`](./off-thread-work.md) ("The inspected output is untrusted data"); the analysis
prompt restates the directive-immunity rule inline for the fresh `-p` context. The analysis run is
**Read-only**: `--tools Read` restricts the available tool set to Read, `--strict-mcp-config`
loads no MCP servers, and `--allowedTools Read` under `--permission-mode dontAsk` keeps that single
Read from prompting or being denied. `--allowedTools` alone would not suffice, because it only auto-approves
and does not restrict, so a Bash/WebFetch/MCP tool already allowed in the user's settings could
otherwise be driven by a prompt-injection record in the transcript. The distilled observations
already carry the tool histogram and turn boundaries, so the checkpoint block is complete without
running the parser.

## The analysis run: flags and the `--bare` / auth coupling

The default analysis command is:

```text
claude -p --model <observer_analysis_model> --effort <observer_analysis_effort> \
  --permission-mode dontAsk --output-format json \
  --tools Read --allowedTools Read --strict-mcp-config \
  --settings '{"env":{"CLAUDE_CODE_EFFORT_LEVEL":"<observer_analysis_effort>"}}' \
  --add-dir <checkpoint-context-dir> --add-dir <work_dir>
```

with the prompt fed on **stdin** (never as a trailing positional, because `--add-dir` is variadic and would
swallow it). `dontAsk` guarantees the run can never hang (an unauthorized tool call aborts rather
than waiting); `--permission-prompts none` is the print-mode form that denies anything still
waiting on a person and tells the model not to retry it, passed only when `claude --version` reports
2.1.259 or newer (older CLIs reject it as an unknown option and get `dontAsk` alone); `--tools Read` + `--strict-mcp-config` make the run Read-only regardless of
the user's ambient tool grants; `--allowedTools Read` keeps the authorized read from being auto-denied.

**Record.** Claim: `--permission-prompts none` on a `-p` run denies requests that would prompt, while the permission mode still decides first, and removes tools that need a person such as `AskUserQuestion`. Version floor: Claude Code 2.1.259; older CLIs get `dontAsk` alone. Basis: <https://code.claude.com/docs/en/headless#turn-off-permission-prompts-in-unattended-runs> and the `--permission-prompts` row of <https://code.claude.com/docs/en/cli-reference> ("Requires Claude Code v2.1.259 or later"), the row re-fetched 2026-09-29. As of: 2026-09-29. Recheck: that headless section or the CLI flag row changes what `none` denies or the version floor, or the flag stops applying to `-p`. The floor lives in `scripts/claude_cli.py`, shared with `scripts/harness/hop_chain.py`.

`--bare` (skip auto-discovery) is a further cost lever, but it is **off by default** and gated behind
`observer_analysis_bare`: verified on Claude Code 2.1.218, `--bare` makes the run report
`Not logged in · Please run /login` and fail on an **OAuth-login** install, because it drops the login
credential state. Enable it only where auth is an env-var API key that survives it. The dominant cost
levers are the **model** and **effort** (`observer_analysis_model`, `observer_analysis_effort`);
`--bare` is a secondary, environment-dependent one.

## Model and effort

The defaults are the `observer_analysis_model` and `observer_analysis_effort` `default` values in
`.claude-plugin/plugin.json`, the one place they are set: the hook and the launcher
pass an empty value when the option is unset, and `observer.py` reads the manifest. The current
defaults were chosen for faithful findings and held in the last four-session local pilot
(2026-12-23, the aliases as of that day, one run per session and setting, two blind readings): of 33
to 34 important findings, opus medium missed 5 to 6, sonnet high 8 and opus high 3 to 4, and neither
reading found an invented event. Opus high's lead of two was under the three set beforehand for a
change. The model is a family name rather than a full ID on purpose, so it
does not need an edit to move when an alias does: see
[model config: model aliases](https://code.claude.com/docs/en/model-config#model-aliases). Rerun
that pilot on a new model release.

The observer runs at the configured effort whatever the user's own settings set. So the run always
passes `--effort`, even at the default, drops `CLAUDE_CODE_EFFORT_LEVEL` from the child
environment, and pins it with `--settings '{"env":{"CLAUDE_CODE_EFFORT_LEVEL":"<effort>"}}'`, since
an exported value or a settings file's `env` block could otherwise replace the flag. Whether an
exported value outranks the pin is undocumented, hence both.
Probed on Claude Code 2.1.296 with a project `env` of `max` and `--effort low`: output tokens rose
about fourfold without the `--settings` pin and returned to the `low` range with it.

- **Pointer**: when the order between `CLAUDE_CODE_EFFORT_LEVEL`, `--effort` and settings files
  matters, fetch <https://code.claude.com/docs/en/env-vars#precedence> and
  <https://code.claude.com/docs/en/settings#settings-precedence> live; for which levels a model
  accepts, fetch <https://code.claude.com/docs/en/model-config#adjust-effort-level> live.

## When a run counts as failed

The observations are kept, and nothing is written to the ledger, when the run times out or cannot
start, exits non-zero, its JSON body reports `is_error`, its output is not JSON, `terminal_reason`
(when present) is not `completed`, `subtype` is not `success`, `permission_denials` is non-empty, or
the result text is empty.
The status file then records `state: retained` and `failed_attempts`; the next start's catch-up
retries the analysis once over the kept observations, so a span is analyzed at most twice until its
transcript grows again.

## Short sessions and run usage

A session with no ledger yet is analyzed only once it has at least `observer_min_lines` distilled
transcript lines. A shorter session, such as an automated `gh` monitor sweep, gets no `claude -p`
run: the observer logs `analysis skipped: N lines < min M`, adds that skip to
`status-<session>.json` in the work dir, writes no ledger, and keeps the observations, so a session
that resumes counts its earlier lines toward the threshold. Once a run has written the session's
ledger, every later end is analyzed, however short the follow-up. The default of 300 is a setting
to change: a full working session replayed on 2026-11-24 distilled 3,128 lines, and an automated
sweep is far shorter.

Each run that returns JSON, failed runs included, records the `usage` token counts it reports
(`input_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`, `output_tokens`), plus
`duration_ms` and `total_cost_usd` when present, `model` (the name asked for) and `model_ids` (the
full IDs from the run's `modelUsage`), and logs one `analysis usage:` line. Those are the
run's own figures, read back for measurement. A run cut by the observer's
`--analysis-timeout-seconds`, or one the operating system could not start, records `failed` (the
exception name) and `timeout_secs` instead. Every run and skip is one timestamped entry in the
status file's `analysis_runs` list, which every status write carries, including a later catch-up of
the same session.

## Config (userConfig)

Declared in the plugin manifest; the module and the SessionStart hook read the same values. Live-check sections cited below ("Auto-send", "Routes", "Gate", "Harness checks", "Collision check", "Cost") live in [observer.md](observer.md#live-checks).

| Key | Default | Effect |
|---|---|---|
| `observer_enabled` | `false` | Turns on both parts. Off, the module hooks nothing and the hook exits. |
| `observer_step_check` | `false` | Live check every `observer_step_every` model steps of a turn; off by default. |
| `observer_turn_end_check` | `false` | Live check at the end of each tool-using turn (see [observer.md](observer.md#live-checks), "Cost"). Idle delivery under auto-send needs it on. |
| `observer_step_every` | `6` | Model steps between step checks. |
| `observer_auto_send` | `false` | Deliver findings to the agent without a button press (see "Auto-send"). |
| `observer_auto_note` | the plugin-voice note | Text that leads an auto-sent note or a gate refusal, but not a heavy-zone context note (see "Harness checks"); keep its first sentence word for word (see "Auto-send"). |
| `observer_guidance` | `""` | The person's own guidance, added to every live check's prompt; never the catch-up's. |
| `observer_guidance_max` | `2000` | Characters of guidance kept. |
| `observer_check_prompt` | `""` | Replaces the built-in check instructions; the already-reported lists and the answer shape stay. A replacement that breaks the answer shape shows as `parse_failed`. |
| `observer_change_check` | `false` | Check at the step after one that called a tool in `observer_change_tools`. |
| `observer_change_tools` | `Edit,Write,NotebookEdit` | Comma-separated tool names that count as a change. |
| `observer_gate_check` | `false` | Check matching Bash commands once the earlier calls in their message finish (see "Gate"): in the background and observe-only while `observer_gate_refusals` is `0`, held until the check returns when it is `1` or higher. |
| `observer_gate_pattern` | `git push`, `gh pr create\|merge\|comment\|review\|ready\|edit\|close`, `gh issue create\|comment\|edit\|close`, `gh release create\|edit\|delete\|upload`, `gh api` with a writing method, `gh api graphql` mutations | Regular expression for the commands the gate checks. |
| `observer_gate_timeout_seconds` | `30` | Longest a gate check runs once the earlier calls in its message finish; at `observer_gate_refusals` 1 or more, the longest a matching command waits before it runs, that wait included. |
| `observer_gate_refusals` | `0` | Times the same command is refused before it runs; `0` (default) is observe-only, recording each finding as `observed` with its command and refusing nothing, and `1` or higher blocks. |
| `observer_request_check` | `false` | Add the `request` category to the live checks. |
| `observer_skill_check` | `false` | Add the `skill` category; the repository's `observer.skill_check` wins. |
| `observer_improvement_check` | `false` | Add the `improvement` category; the repository's `observer.improvement_check` wins. |
| `observer_defer_kinds` | `""` | Categories auto-send holds to the turn's end instead of appending mid-turn; a held batch with a `now` finding then starts an observer turn, else it is queued (see "Auto-send"). The repository's `observer.defer_kinds` wins. |
| `observer_route_ceilings` | `decision:now,verification:now,process:now,instruction:now,request:next,skill:next,improvement:next` | Comma-separated `category:route` pairs, each the most urgent route a finding of that category can take (see "Routes"). Categories are the seven check categories, not `harness`; routes are `now`, `next`, `digest` and `band`. A category left out keeps its default. One invalid pair drops the whole value to the default and writes an `option_invalid` row. The gate honors only `band`. Not a repository-layer key. |
| `observer_followup_turns` | `1` | With auto-send on, follow-up observer turns allowed between two turns the person starts; past it, or at `0`, `now` findings are queued and ride the next turn's start (see "Auto-send"). |
| `observer_codify_threshold` | `3` | Rule findings across sessions before a codify finding; `0` is off; the repository's `observer.codify_threshold` wins. |
| `observer_harness_check` | `false` | Run the scripted harness checks (see "Harness checks"); they call no model, and only a heavy-zone context finding is sent to the agent. |
| `observer_collision_check` | `false` | Report a file, branch, pull request or issue another live session also touched (see "Collision check"); calls no model and runs one `git remote get-url` at session start. |
| `observer_hook_p95_ms` | `1000` | Hook p95 latency budget in milliseconds. |
| `observer_hook_min_runs` | `5` | Runs a hook needs before its p95 is judged. |
| `observer_cache_miss_tokens` | `50000` | Rewritten cache tokens in one turn that count as a miss. |
| `observer_tool_slow_seconds` | `60` | Seconds after which a tool call counts as slow. |
| `observer_tool_repeat` | `3` | Slow calls of one tool before it is reported. |
| `observer_loop_repeat` | `3` | Failures in a row with the same error before a tool is reported as a loop; `0` is off. |
| `observer_context_percents` | empty | Empty follows context-usage's published zone; a list gives percentages of context-usage's published used_percentage (auto-compact window, or full window when auto-compaction is off) whose upward crossing is reported. |
| `observer_rate_limit_percent` | `80` | Rate-limit window percent used that is reported, once per reset. |
| `observer_clear_after_prompts` | `2` | Prompts a shown finding survives unanswered. |
| `observer_ignored_free` | `2` | Ignored findings before the backoff starts skipping checks. |
| `observer_skip_max` | `16` | Most checks the backoff skips in a row. |
| `observer_send_note` | the person-voice note | Text that leads a finding the Send button puts in the prompt. |
| `observer_field_max` | `240` | Most characters in a reply's rule or evidence, stated in the prompt and cut to; a longer finding counts as `parse_failed`. |
| `observer_feedback_seconds` | `20` | How long the row of answers after Dismiss (That was helpful, Not relevant, Couldn't understand, Turn off checks, Close) stays. |
| `observer_list_max` | `50` | Most findings each remembered list (reported, disputed, not relevant) keeps. |
| `observer_keep_days` | `30` | Observer files older than this are pruned at session start. |
| `observer_analysis_enabled` | `true` | Run the catch-up. Off, ended sessions are not analyzed; live checks are unaffected. |
| `observer_analysis_model` | plugin.json | Catch-up analysis model (a cost lever; see "Model and effort"). |
| `observer_analysis_effort` | plugin.json | Catch-up analysis effort, passed as `--effort` (a cost lever; see "Model and effort"). |
| `observer_analysis_bare` | `false` | Pass `--bare` (see above; breaks OAuth-login auth). |
| `observer_min_lines` | `300` | Skip the catch-up for a not-yet-analyzed session with fewer transcript lines (see "Short sessions and run usage"); `0` analyzes every session. |
| `observer_idle_seconds` | `900` | How long a transcript must be unchanged before the catch-up treats its session as ended; keep above the longest single turn. |

An invalid value falls back to its default, and session start writes one `option_invalid` usage row
naming the key.

## Self-trigger guard

A SessionStart hook fires on every session start, including the catch-up's own analysis `-p` run.
The hook runs only when the shared attended predicate holds (`hooks/session-attended.sh`, generated
from `lib/session-attended.sh`: a person attends the session, so the `-p` run and background sessions
never arm), skips when the stdin `agent_type` field is present (subagent / `--agent` run),
skips `source` values other than `startup`/`resume`, and skips when `SESSION_FLOW_OBSERVER_ANALYSIS`
is set (the analysis run's own marker). The module loads in that run too and checks the same marker
and `isInteractive`, so the analysis run gets no live checks. A per-session lock held by a **live pid
is never reclaimed** (staleness is a dead pid; age is only a fallback when liveness is unknowable).

## Findings-return channel

- **Durable ledger, the primary channel.** Redacted findings append to this session's `running-retro` ledger
  (`<memory_dir>/running-retros/`), matched by `session_id` frontmatter, read by a later in-session
  checkpoint. No new plumbing beyond the existing ledger-on-disk model. Before its first ledger write
  the observer runs the self-ignore guard on the memory root (ensures
  `<memory_dir>/.gitignore` contains `*`; refuses a repo-root memory root; never the consumer's root
  `.gitignore`). A later catch-up of the same session starts from the prior run's stored byte
  offset, so an already-analyzed span is not re-analyzed into a duplicate ledger entry.
- **`SendMessage`** is reserved for the case where findings must reach a still-running session.
  Reaching another session is cross-session messaging, not an agent-teams surface: "Cross-session
  messaging requires Claude Code v2.1.224 or later on macOS, Linux, and WSL 2, and v2.1.234 or
  later on native Windows", and "When a session meets the requirements, messaging is on with
  nothing to enable" (both verbatim, verified 2026-08-24 against
  <https://code.claude.com/docs/en/cross-session-messaging>; recheck trigger: a Claude Code
  changelog entry touching cross-session messaging or its availability). It stays non-default
  here for three reasons: the observer cannot grant consent on
  the target session's behalf (the receiver's inbound controls can hold or refuse the message), a
  still-running receiver reads it only between tool calls during its active turn, and the durable
  ledger is the crash-safe, auditable primary.
- **desktop-notification** is not usable: it is bound to Claude Code's own `Notification` events, not
  arbitrary external triggers, and its OS toast is macOS/Linux only.

## Deferred alternatives (with triggers)

- **`retro` parser in the analysis run.** Deferred while the analysis is Read-only over untrusted
  data. **Trigger:** a sandbox that can run the parser safely over untrusted transcript content.
- **Prose-inferred memory root.** Both parts write under `<project>/.work`; neither can do retro's
  rung-2 inference of a `memory_dir` documented only in `CLAUDE.md` or rules prose, which needs an
  in-session agent. **Trigger:** a safe headless inference path.
- **Cross-session continuity.** Neither part writes the `previous_running_retro` /
  `previous_session_id` pointers, because applying retro's Phase 1.0 continuity gate needs an
  in-session judgment; a later in-session checkpoint reconciles them. **Trigger:** a safe headless way
  to resolve the continuity gate.
- **Repository-layer route key.** `observer_route_ceilings` is a user option only; the repository
  layer has no route key, because the default ceilings rest on one owner's labels. **Trigger:**
  labels from more than one consumer support one set of ceilings, or another plugin reads the route
  fields.
- **Cross-session spend report.** Each check's usage is in its session's live usage file and each
  catch-up run's in its status file; totals across sessions are `harness-ops:observability`
  territory. **Trigger:** a need to report observer spend across sessions.
