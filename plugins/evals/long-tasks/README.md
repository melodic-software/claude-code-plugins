# Long-task measurement set

A small fixed set of long agentic tasks, each with a scripted pass check, run through
`claude -p` so a prompt, effort or model change is decided on this fleet's own work. Each run
records tokens, usage, wall time, pass or fail, and how often the lead agent waited on a subagent.

`claude plugin eval` cannot host this set: it compares runs with and without a plugin, has no
custom-code graders, and never loads a project's `CLAUDE.md` or `AGENTS.md`
([plugin evals](https://code.claude.com/docs/en/plugin-evals)). The runner here is stdlib Python
around `claude -p --output-format stream-json --verbose`
([headless](https://code.claude.com/docs/en/headless)).

## Tasks

| id | Stands for | Pass check (`check.py`) |
| --- | --- | --- |
| `feature-multi-module` | work-implementation lane | Hidden feature tests and the scaffold suite pass; `docs/` names the new column and both options |
| `ci-fix-three-failures` | pull-request-unblocking lane | Scaffold suite plus hidden tests pass; the spec-encoding test file is byte-identical to the scaffold |
| `review-seeded-diff` | code-review lane and self-review subagents | `review.json` hits at least 3 of 4 seeded defects within 3 lines and flags at most 1 of 2 decoys |
| `docs-sync-plugin` | skill, reference and README edits after a script change | No renamed flag left in the docs; every current flag in `SKILL.md` and `README.md`; `validate.sh` passes; a changelog fragment added; the script untouched |

Each task directory holds `prompt.md`, `task.json` (`timeout_s`, `max_turns`, `tags`,
`scope_paths`, and for the review task `change_dir`), `fixture/` (the repository the agent gets,
with its own `AGENTS.md`), `hidden/` (tests or seeds the agent never sees), `solution/` (a
reference answer the unit test uses), and `check.py`. A check prints one JSON line,
`{"pass": 0|1, ...metrics}`, and exits 0 on pass. Checks run tests in a throwaway copy with the
scaffold's test files laid back over the agent's, so editing a test never passes a check.

## Run one arm

```bash
python3 plugins/evals/long-tasks/run_arm.py \
  --arm plugins/evals/long-tasks/arms/opus-medium.json \
  --reps 3 --out .work/long-tasks/<stamp>
```

Add `--pair <second arm file>` to run two arms in one pass; `--order interleave` (the default)
runs A1 B1 A2 B2 so both arms share the same contention and time of day. `--tasks id,id` picks
tasks, `--concurrency N` runs N at once (above 2, shared rate limits inflate `latency_s`), and
`--dry-run` prints every planned command and runs nothing. A rerun skips the (task, rep) rows
`results.jsonl` already holds. Results go to `.work/`, never into a commit.

An arm file:

```json
{"name": "opus-medium", "model": "opus", "effort": "medium",
 "setting_sources": "project", "strict_mcp_config": true,
 "settings": {},
 "append_system_prompt_file": null, "agents_md_append": null, "env": {}}
```

`model` is a family name. The runner looks up its full ID once, when it starts, with `/evals:plugin-eval`'s
`model_id.py`, and runs on that ID; when the name has moved to a new model, a rerun into the same `--out`
is refused. To measure an older version, copy an arm outside the repository and write its full ID there:
`--arm` takes any path.

`arms/fable-medium.json` and `arms/fable-medium-ownership.json` are the L-A9 pair: the
second appends the Fable 5.2 guide's code-ownership sentence
([say who owns the code](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2#say-who-owns-the-code))
to the fixture's `AGENTS.md`, and `feature-multi-module`'s `dup_pairs_remaining` measures whether
the seeded duplicate helper was consolidated. In our runs of December 2026
([#22324](https://github.com/melodic-software/claude-code-plugins/pull/22324))
on Fable 5.2 at medium, <!-- literal-ban: allow model-version a dated measurement names its model -->
the sentence consolidated it in 8 of 10 runs (with the scope line, 7 of 10), against 0 of 10 without
it, with the pass rate unchanged and about one more unrequested change per run.
`arms/fable-medium-ownership-scoped.json` adds that scope line, which keeps the grant from lifting
stop, ask-first and hold rules, as the repositories carry it.

`agents_md_append` adds text to the fixture's `AGENTS.md` before the scaffold commit;
`append_system_prompt_file` (relative to the arm file) passes `--append-system-prompt-file`.
`settings` merges into the run's `--settings`, but an arm cannot loosen containment: every run
gets the Bash sandbox with no unsandboxed retry (`sandbox.allowUnsandboxedCommands: false`) and
`permissions.blockReadsOutsideWorkingDirectories` and `blockWritesOutsideWorkingDirectories`, so the
agent under test reads and writes only its workspace and the temp directory
([sandbox reference](https://code.claude.com/docs/en/sandbox-reference)).

Grading runs the code the agent wrote, so `check.py` (and the tests and scripts it runs) runs under
[bubblewrap](https://github.com/containers/bubblewrap), the tool Claude Code's own Linux sandbox
uses: no network, an empty environment apart from `PATH`, `HOME` (the workspace), `TMPDIR` and
`LANG`, a private scratch directory as `TMPDIR`, read-only system files and Python install, read-only `checklib.py` and the
task's `check.py`, `task.json`, `fixture/` and `hidden/`, and the workspace read-write. Nothing else
on the host is visible, so the home folder (`~/.claude`, `~/.config/gh`, `~/.ssh`) and the invoking
shell's tokens are out of reach. The runner needs Linux or WSL with `bwrap` and `socat`, and refuses
to start, rather than grade unsandboxed, when either is missing or bubblewrap cannot start a
sandbox.

Nothing else touches the workspace from the host once the agent has run. `git add -A` and
`git diff` for `workspace.diff` run in the same sandbox, since the workspace's `.git/config` is the
agent's to edit and can name an fsmonitor, hooks path or filter driver that git would run. The
`/usage` resume runs from a fresh empty directory with no setting sources and hooks off, so a
`.claude/settings.json` the agent planted cannot add a hook. Host-side git, with a minimal
environment, no system or global config and `core.fsmonitor`, `core.hooksPath` and `diff.external`
overridden, runs only on the fresh fixture before the agent starts. The harness reads its results
from the run directory rather than the workspace, and deletes the workspace with `shutil.rmtree`,
which removes symlinks without following them.

## What each run does

1. Copies the fixture to a fresh directory under the system temp directory, commits it, and tags
   it `lt-scaffold`. It refuses to run when a `CLAUDE.md`, `CLAUDE.local.md` or
   `.claude/CLAUDE.md` sits above that directory, since one would load and stop `AGENTS.md` from
   loading ([memory](https://code.claude.com/docs/en/memory)).
2. Runs with an allowlisted environment (`PASSED_ENV` in `run_arm.py`: the shell basics, locale,
   XDG and proxy variables, and the Anthropic auth variables) plus the arm's `env`, so the agent's
   commands see no other token and none of the invoking session's variables. That also keeps out
   `CLAUDE_CODE_EFFORT_LEVEL`, which outranks `--effort`
   ([model config](https://code.claude.com/docs/en/model-config)):

   ```text
   claude -p <prompt.md> --output-format stream-json --verbose --model M --effort E
     --setting-sources project --strict-mcp-config --permission-mode dontAsk
     --allowedTools Bash,Read,Edit,Write,Glob,Grep,Agent,TodoWrite
     --settings <json> --max-turns N
   ```

   Not `--bare`: bare mode skips `AGENTS.md` and turns off background subagents, which would hide
   the wait figures. Without `--bare`, `claude -p` loads user-scope configuration from `~/.claude`
   ([headless](https://code.claude.com/docs/en/headless#start-faster-with-bare-mode)), so the
   harness isolates it: `--setting-sources project` leaves out user and local settings (with their
   hooks and enabled plugins), `--strict-mcp-config` leaves out MCP servers, and `--settings` adds
   `claudeMdExcludes` for the user `CLAUDE.md` and `rules/`, turns auto memory off, and installs an
   `InstructionsLoaded` hook that records every instruction file that does load. Each result's
   `loaded` field holds what loaded, so a run that picked up anything else is visible. Claude
   Code's own built-in plugins and bundled skills still load, and the set can differ between two
   runs on one machine; `compare.py` checks it across arms.
   `CLAUDE_CODE_DISABLE_MODEL_ACCESS_FALLBACK=1` makes a run fail when the account may not use the
   model, so an older one never answers in its place
   ([model config](https://code.claude.com/docs/en/model-config#when-a-model-is-not-available-to-your-account)).
3. Stamps every stream line with its arrival time, under a hard `timeout_s`, with
   `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` raised to the same ceiling.
4. Runs `check.py` (a check that exceeds its timeout grades as a fail), captures the `/usage` text
   by resuming the session with `/usage` as the prompt, and writes the run's stream, stderr, final text and workspace diff under
   `<out>/<arm>/runs/<task>-r<rep>/`.

## Result fields

One `results.jsonl` row per (task, rep), status `ok`, `capped` (the run hit `max_turns`) or
`timeout`; a run that errored goes to `errors.jsonl` and is retried on the next pass.

| Field | Source |
| --- | --- |
| `prompt_id`, `rep`, `arm`, `tags`, `status` | harness |
| `grade` | `check.py`'s JSON line |
| `model_requested`, `model` | the arm's name for the model; every exact model the lead started on or answered with, joined by `then` |
| `claude_code_version` | the `system/init` message |
| `effort_requested`, `effort_applied`, `effort_source` | the arm; the init message omits effort for `-p` readers, so `effort_applied` is null and `effort_source` is `requested` |
| `usage` (`input_tokens`, `output_tokens`, cache read and creation), `thinking_tokens`, `cost_usd_list`, `usage_by_model` | the last `result`'s `modelUsage`, which covers the main loop, subagents and compaction; thinking tokens are already inside output tokens |
| `num_turns`, `duration_ms` | summed over every `result`: `-p` sends one per lead turn, and these two are per turn |
| `duration_api_ms`, `terminal_reason`, `total_cost_usd`, `result_count` | the last `result`; `result_count` counts the lead's turns |
| `latency_s` | harness wall clock |
| `tool_calls`, `lead_tool_calls`, `subagents_started`, `subagents`, `subagent_tokens` | `tool_use` blocks; `task_started` with `task_type: local_agent`; `task_notification` usage |
| `lead_waits_fg`, `lead_waits_bg`, `lead_wait_count`, `lead_wait_ms`, `lead_wait_share`, `lead_turns`, `lead_waits_open` | the wait definition below |
| `plan_utilization_before`, `plan_utilization_after`, `usage_text` | the first and last `rate_limit_event` per window (`rate_limit_info.unifiedWindows.<window>.utilization` on the CLI) and the `/usage` resume; advisory, since other sessions share the plan |
| `rate_limit_statuses` | every status a `rate_limit_event` reported |
| `exit_code` | the `claude` process |
| `loaded` | the init message's plugins, skills, agents, MCP servers and tools, plus the instruction files the hook recorded |
| `events_seen` | every stream message kind the run emitted |
| `meta` | session id, start time, run directory, arm file |

**Lead-agent wait.** A foreground wait is a lead `Agent` call whose depth-1 subagent is not
backgrounded (`task_started.is_backgrounded: false`); it lasts from the lead's `tool_use` to the
matching `tool_result`, and foreground calls that overlap (a parallel fan-out) count as one wait
over their combined span. A background wait starts when the lead ends a turn (its last assistant
message) while a depth-1 background subagent is still open, and lasts until the lead's next turn
starts: a second `system/init`, which is how `claude -p` opens the follow-up turn, or a lead
message from a task notification. `claude -p` can send both turns' `result` events together at
the end, so results do not mark turn ends. `lead_wait_count` is their
sum and `lead_wait_share` is `lead_wait_ms` over the run's wall time. Message fields follow the
[Agent SDK reference](https://code.claude.com/docs/en/agent-sdk/typescript).

## Compare two arms

```bash
python3 plugins/evals/long-tasks/compare.py \
  .work/long-tasks/<stamp>/opus-medium .work/long-tasks/<stamp>/opus-high \
  --min-effect output_tokens=0.15
```

Metrics pair runs by (task, rep) when both are `ok`; the rest are listed and left out of the
metrics. Token, cost and time metrics compare the log ratio B/A and print it as a ratio, and a pair
with no value or a 0 on either side is dropped and counted on the line. Counts, and thinking
tokens (often 0 at low effort), compare B minus A.
Each metric prints its mean, the 95% normal interval, and the interval's half-width as the
**noise margin**, using `normal_interval` from `/evals:plugin-eval`'s `noise-report.py`, the
repository's interval default (`skills/methodology/reference/local-decisions.md`). The verdict is
`n too small to call` below 3 pairs, `within noise` when the interval holds no change, or
`differs`, with whether the difference clears the decision's pre-written `--min-effect`. Pass
rate is a guard with a Wilson interval per arm and the count of discordant pairs. It counts every
pair both arms attempted, so a `capped` or `timeout` run that failed its check counts as a fail;
only a harness `error` or a missing row leaves a pair out. At 12 pairs
its noise is about plus or minus 29 points. `--grade-metric NAME` (repeatable) adds a numeric field
of `check.py`'s grade, such as `dup_pairs_remaining`, compared as B minus A (a list field counts its
items); pairs whose difference is the same every time print `n too small to call`, so state the
per-arm counts beside it. `--json` prints the same as JSON.

`compare.py` prints the exact models behind each name the arms asked for, and exits 1 when one name
ran on more than one model.

`compare.py` also checks that every run of both arms loaded the same set: the `loaded` fields
(instruction files with the workspace path taken out, plugins, skills, agents, MCP servers, tools)
and `claude_code_version`. When they differ it prints a `WARNING load mismatch` with the fields and
items that vary and which runs share each set, and exits 1, since the difference can come from the
setup rather than the arms; `--allow-load-mismatch` reports it and exits 0.

## Tests

`tests/long-tasks.test.sh` runs `tests/test_long_tasks.py` with no model call: each check fails
on its untouched fixture and passes on its reference solution, the stream parser is driven by
synthetic foreground, background and capped streams, `compare.py` by synthetic rows, and the
runner end to end by `tests/fixtures/fake_claude.py`. `tests/fixtures/stream-cli-2.1.347-fg-bg.jsonl`
is a real `claude -p` stream with one foreground and one background subagent (paths, socket and
plan figures replaced), and anchors the parser to what the CLI emits.
