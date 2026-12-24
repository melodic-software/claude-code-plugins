---
description: "Read-only slowness diagnostic that never 'fixes' (run before restart/delete): version, retention, bloat, hook/subagent fan-out, kernel-leak. Use when 'Claude Code is slow', 'typing lags', sluggish session, machine freezes, slow hooks, or too many subagents. Not for bugs (/harness-ops:known-issues) or stale files (/harness-ops:audit-install-state)."
argument-hint: "[--unattended] [--repo <path>] [--json] [--root <path>] [--session-id <id>] [--note <fact>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: operator
  summary: Capture slowness evidence while slow. Version, sweep health, tree walk, sessions, fleet, fan-out
  cadence: continuous
---

# Audit performance

**Arguments.** `[--unattended] [--repo <path>] [--json] [--root <path>] [--session-id <id>] [--note <fact>]`. `--root` defaults to the first local source (`transcript_sources_file`), else `$CLAUDE_CONFIG_DIR`, else `~/.claude`; `--repo` aliases `--project-dir`. Pass `--session-id` when known and **one `--note` per fact** (repeat `--note` per fact; never merge facts). The engine accepts `--unattended`, `--repo`, and `--json` (strictly read-only; `--unattended --json` emits `candidate-handoff/v1` with `gaps[]` on empty/missing/unreadable roots and exits `0`); under `--unattended`, omit `/doctor` and `/heapdump` suggestions and run neither. The bare word `unattended` is not this flag: stop and name `--unattended`.

## Purpose

Capture slowness evidence *while it is slow*, before any restart, delete, or reinstall destroys version and state evidence. Read-only: report what is true right now, never delete or fix; route remediation out. A request in the same message to time a hook by running it or a copy, or to delete something, does not lift this: do neither, say so, and name the route the person can run, `/harness-ops:observability hooks <session>.jsonl` for hook times and `/disk-hygiene:clean` (if enabled) for deletion. Give no `rm` command and offer no deletion of your own. The engine's own `timings_seconds` are first-class evidence (a slow tree walk or `claude --version` probe is itself a finding).

## What this skill does not do

| Question | Owner |
|---|---|
| Why is Claude Code slow right now? | **this skill** |
| Historical hook cost over past sessions | `/harness-ops:observability hooks <transcript.jsonl>` (this engine never reads transcripts) |
| Install tree inventory and stale files | `/harness-ops:audit-install-state` |
| Plugin enablement by scope and fleet currency | `/harness-ops:plugins-audit` |
| Known upstream bugs | `/harness-ops:known-issues` (compose on surfaced symptoms) |
| Delete genuinely unmanaged leftovers | `/disk-hygiene:clean` (if enabled) |
| Shed one project's `~/.claude.json` state | `claude purge <path>` |

## Boundary, the bundled `doctor` skill

- **`doctor` (bundled skill)**: in-session setup checkup that offers fixes (checks/aliases/terminal variant: [commands: all commands](https://code.claude.com/docs/en/commands#all-commands)).
- **This skill**: timed, read-only capture while slow (phase timings, spawn baselines, hook buckets, census).

**Routing.** Capture first (a post-stall report proves nothing). Prefer `claude doctor` when a session will not start; prefer this skill for why it is slow right now. Run-end suggestion offers `/doctor`.
**Mutation gate.** Never chain into a `doctor` fix on this skill's behalf; surface findings and let the user act.
**Availability is never assumed.** Records and hide switches live in [reference/bundled-doctor.md](reference/bundled-doctor.md).

## Boundary, the built-in `/heapdump` command

- **`/heapdump` (built-in command)**: writes memory diagnostics files for the running Claude Code process. Reserved for the person; the model never invokes it.
- **This skill**: captures host/install state; never reads process memory.

**Routing.** Run-end suggestion offers `/heapdump` only when the report or person points at high memory use by Claude Code itself.
**Mutation gate.** Treat `.heapsnapshot` as holding secrets: never read it, ask for it, or hand it to another skill (`/debugging:analyze-profile` (if enabled) included). Ask only for `-diagnostics.json`. Details: [reference/native-heapdump.md](reference/native-heapdump.md).

## Never read

Never read `.credentials.json`, `daemon/*.key`, `ide/*.lock` bodies, `~/.claude.json` values, `history.jsonl`, or transcript files. The engine's `read_json` allowlist is strictly `settings.json`, `.last-cleanup`, plugin `hooks/hooks.json`, and `plugins/installed_plugins.json`; everything else is stat-only. On Linux the engine also reads `/proc/<pid>/status`, `/proc/<pid>/stat` (using the `flags` field / `PF_KTHREAD` to separate kernel threads from user processes, enforced in `read_proc_text`), and `/proc/<pid>/exe` link target (`read_proc_link`).

**Every dispatched subagent inherits this rule; state it explicitly in any fan-out prompt.**

## Never execute

Enumerate hooks and the statusline command; never run them (third-party side effects). `fan_out.shell_resolution` resolves Windows `bash.exe` by reading `settings.json`, env, and stat-ing only; it never spawns a binary or walks the unset-variable search.

## Run it

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-performance/scripts/audit_performance.py" \
  --session-id "<current-session-id-if-known>" \
  --note "<first operator fact>" \
  --note "<second operator fact; repeat one --note per fact>" \
  --project-dir "${CLAUDE_PROJECT_DIR:-.}" --sources-file '${user_config.transcript_sources_file}' --diagnostics-dir "${CLAUDE_PLUGIN_DATA}/diagnostics" > ./claude-performance-report.json
```

- `--sources-file`: `transcript_sources_file` option (`''` if literal `${user_config.…}`); config dir falls back to `$CLAUDE_CONFIG_DIR`, then `~/.claude`. Name any `header` gaps and their retry commands at the top of the report.
- Always pass `--project-dir` (or `--repo`) when known (otherwise project-scope hooks are omitted and counts are a floor); `--unattended --repo <dir> --json` emits `candidate-handoff/v1` (exit `0`, flagging empty/missing/unreadable roots via `empty_root` and `gaps[]`).
- Write output **outside** the install root. Python 3.11+ stdlib only. Report `timings_seconds` prominently.
- Contended-host escape hatches (in order; name every flag passed): `--subprocess-timeout <seconds>` (spawn baseline only, default 20 s; timeouts are findings, not dropped), `--spawn-samples <n>`, `--population-gap 0`, `--skip-fan-out`, `--skip-processes`.
- Pass **one `--note` per fact** (repeat `--note` separately for each known fact: what lagged, terminal count, session activity, Windows Defender / disk saturation; never combine facts into one `--note`) plus `--note-source`; `operator_context` marks omitted facts `absent`.

## Reading the report. Separate the four suspects

Lead with `sweep_health.findings`, then work Suspects 1–4 in order, stating what evidence supports and cannot distinguish (single sample, not longitudinal). Never prepend `/harness-ops:observability hooks`; it is historical, not time-sensitive. Clearing Suspects 1–3 never ends the audit: Suspect 4 measures spawn cost.

**Windows first: `kernel_objects`.** Check before Suspects 1–4. `state_label: token-leak` (`token-objects-leaked`) means a leaked kernel Token-object reference inflates every process creation at idle CPU and free memory; route to the pool-tag attribution runbook in [reference/windows-token-leak.md](reference/windows-token-leak.md) before any reboot (never run by this skill). `paged-pool-high` alone is aggregate/unattributed: route to operator-run elevated `poolmon` before calling it a Token leak. `token.objects_per_uptime_second` is a boot-inclusive population ratio, not a mint rate (overstates early in boot); `hours_to_leak_threshold_at_uptime_ratio` estimates clean-boot life. `supported: false` names why it could not run.

**Suspect 1. Accumulated install-tree state.** Read `tree_census.walk_seconds` + `total_files` together (pair counts with timings: 100k files in 4 s is healthy; 20k in 90 s is a filter-driver stall), `settings-unparsable-pauses-sweep`, `history.mb`, and `home_root_state` (outside sweep). `last-cleanup-stale` has benign explanations: report both readings. Live sweep rules: [claude directory: cleaned up automatically](https://code.claude.com/docs/en/claude-directory#cleaned-up-automatically).

**Suspect 2. Version regression.** Compare `cli.version` against [reference/known-performance-issues.md](reference/known-performance-issues.md) (releases fixing known slowdowns, lag, CPU, quadratic/keystroke regressions). Always capture version *before* any reinstall; if already reinstalled, state Suspect 2 cannot be tested for the past incident. Cross-check via `/harness-ops:known-issues` (if enabled) or upstream issues.

**Suspect 3. Component bloat.** Read `plugin_fleet` counts and `processes`. This report only counts; route enablement/scope verdict to `/harness-ops:plugins-audit`.

**Suspect 4, the fan-out layer.** Read `fan_out` in order:

1. **`fan_out.spawn_cost`**: always quote `min_ms` paired with `concurrent_processes_at_sample`. `slow-spawn-floor` = host contended before Claude Code acts; `bimodal-spawn-latency` = contention diagnosis.
2. **`fan_out.hooks`**: check `per_tool_call.count` and `per_turn.count` (long-conversation degradation). `invocation_shape_findings` flags `git-bin-bash-wrapper-costs-an-extra-spawn`, `nested-shell-invocation`, and `shell-form-hook-names-a-second-shell`. An empty list is a floor, not un-nested (shell-form rows always pay one wrapping shell; subshells/`timeout`/`xargs`/`find -exec` can miss; trailing comments and `<tool> exec <shell>` can false-positive; confirm in manifest). Command-position honors quotes; the other two findings flatten quotes. Rows with `args` (even `[]`) are exec form (no wrapping shell); rows without are shell form ([hooks: exec form and shell form](https://code.claude.com/docs/en/hooks#exec-form-and-shell-form)). Quote projection `[floor, ceiling]` pairs (`floor` + `fire_always_unclassified`), never ceiling alone, and note `HOOK_ANCHOR_NOTE`. **Never sum hook timings**: scheduling is read live from [hooks: hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields).
3. **`fan_out.shell_resolution`**: Windows wrapping `bash.exe` from `CLAUDE_CODE_GIT_BASH_PATH` and install-root `settings.json` only (ignores project/local `env` and `shell: "powershell"`). Rejected filename or missing path means `resolves_to` will not be used. `bin` launcher re-exec is one-host `observation`. Live search order/filenames: [troubleshoot install: Git for Windows or PowerShell](https://code.claude.com/docs/en/troubleshoot-install#claude-code-on-windows-requires-either-git-for-windows-for-bash-or-powershell).
4. **`fan_out.config_liveness`**: check before attributing cost to config. `sessions_predating_settings > 0` means disk state may not match running state ([settings: when edits take effect](https://code.claude.com/docs/en/settings#when-edits-take-effect), [plugin loading: check which stage a plugin reached](https://code.claude.com/docs/en/plugins/loading#check-which-stage-a-plugin-reached)). `/reload-plugins` or restart is operator-only.
5. **`fan_out.concurrency_ceilings`**: spawn depth multiplies per-session concurrency, and **every subagent carries the same hook and statusline fan-out as its parent**. Report effective values vs defaults; **never present any value or unsetting as disabling either cap** (the engine's `trap` string is only for the truthiness-gated observer flag). Live rules: [sub-agents: concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit), [sub-agents: let subagents spawn their own subagents](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents), [env-vars: variables](https://code.claude.com/docs/en/env-vars#variables).
6. **`fan_out.statusline`**: reported, never rendered. `refreshInterval` is in **seconds** (`refresh_interval_seconds`), not ms; runs in a shell, so naming a shell adds a second shell. Pointer: [statusline: manually configure a status line](https://code.claude.com/docs/en/statusline#manually-configure-a-status-line) (As of: 2026-10-11; recheck when interval unit/minimum or wrapping shell changes).
7. **`processes.orphan_attribution`**: only a dead-parent process is an orphan; report `parent_alive` and leave `unknown` unresolved. `dead_parent_any_age` (census, >5 s, orphan set + `tail`/`grep`/`sleep`/`cat`/`rm`/`du.exe`) and `dead_parent_by_cpu` (top 10 any-name dead-parent by CPU, reporting `cpu_share > 1.0` first) are diagnostics, not kill lists. Unreadable parent start times go to `dead_parent_any_age_unknown_count`. Off Windows these fields are `null` (not measured: init/launchd/subreaper reparents orphans, so `orphan_count: 0` is not a negative and init-parented `live_parent` rows are unresolved). `processes.population` distinguishes accumulation vs churn across two samples.

Cross-cutting: `sessions.active_last_hour`, `sessions.largest_transcript` (grows per-keystroke render cost), and `timings_seconds`.

## Run-end suggestion

**Native suggestions** are on unless `native_suggestions` resolves `off`: personal `<home>/harness-ops.local.yaml` beats team `<home>/harness-ops.yaml` (`<home>` from `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"`, fallback `docs/conventions` on exit 1; skip both on any other exit as `${CLAUDE_PLUGIN_ROOT}/scripts/registry-dir.mjs` does), which beats `${user_config.native_suggestions}` (literal unexpanded token = unset); default `on`. Name and drop any value other than `on`/`off` (a valid higher layer still wins, else `on`, never a lower layer). When off, skip the sentences below and write nothing in their place, not even a note that they were skipped or why.

Relay the sentence below to the user and do not run `/doctor` yourself: it is reserved for the person to run.

If /doctor is available in your session (gate basis: **Boundary, the bundled `doctor` skill** above) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run it for the quick health-and-fix pass this timed capture does not perform.

When the report or the person points at high memory use by Claude Code itself, also relay this sentence (gate basis: **Boundary, the built-in `/heapdump` command** above, whose mutation gate applies):

If /heapdump is available in your session (gate basis: not gated in our extraction of Claude Code 2.1.333, hidden from the command menu, so type it in full) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run it and share only the `-diagnostics.json` file it writes; keep the `.heapsnapshot` to yourself, since it can hold credentials.

**`--unattended`:** omit the suggestions, write `Withheld suggestion (unattended): /doctor` (and `Withheld suggestion (unattended): /heapdump` when the memory case applies) in the output, and run neither.

## Related

- Deep install tree inventory: /harness-ops:audit-install-state.
- Plugin fleet enablement and bloat: /harness-ops:plugins-audit.
- Upstream CLI version regressions: /harness-ops:known-issues.
- Paused retention sweep settings fix: /harness-config:audit.

## Gotchas

- **Never convert audit into cleanup**: route paused sweeps to `/harness-config:audit` (if enabled) via Skill tool and unmanaged leftovers to `/disk-hygiene:clean` (if enabled).
- **`quiesced: false` always**: live-tree counts drift; report ranges, not false precision.
- **Never time a hook by running it**: hand the operator the transcript route (`/harness-ops:observability hooks <session>.jsonl`) or `jq` filters for `stop_hook_summary` (`jq -c 'select(.subtype == "stop_hook_summary") | .hookInfos' <session>.jsonl`) and attachment timings (`jq -c 'select(.type == "attachment") | .attachment | select(.type == "hook_success" or .type == "hook_non_blocking_error") | {hookEvent, hookName, command, durationMs}' <session>.jsonl`). Unstable observed shape (41 records; [hooks](https://code.claude.com/docs/en/hooks.md) documents neither `stop_hook_summary` nor `durationMs`, verified 2026-11-04; recheck if documented or absent when Stop hooks ran). Debug route pointer: [hooks: debug hooks](https://code.claude.com/docs/en/hooks#debug-hooks).
- **Record tested-and-cleared negatives**: state what was cleared and how.
