# session-flow settings

The keys session-flow's skills read in their own text, one row each. A key is set per user through
the plugin's `userConfig` option of the same name and per repository in
`docs/conventions/session-flow.yaml`, validated by
[`schemas/session-flow.schema.json`](../schemas/session-flow.schema.json). No `~/.claude` file,
`.claude/` file or personal override sets these keys. `/session-flow:setup apply` writes the repository
file after validating it against the schema; `/session-flow:setup check` validates it. The observer and `audit_sessions_*` options are
`userConfig` only; the README's Options reference lists them. So are `cloud_route` (`offer` or
`off`, default `offer`: under `off`, `/session-flow:workflow continue` never mentions a cloud
session) and `retro_offer` (`offer` or `off`, default `offer`: under `off`,
`/session-flow:workflow wrap-up` offers no retrospective). The six `away_*` keys below are
`userConfig` only too.

| Key | Values | Default | Reader | Level rule |
|---|---|---|---|---|
| `worker_continuation` | `resume`, `respawn` | `resume` | `/session-flow:orchestrate` (priming addendum only; export modes omit it) | repository file over user option over default |
| `wip_commit` | an unquoted `true` or `false` | `false` | `/session-flow:handoff` ("WIP commit on an explicit pause") | repository file over user option over default |
| `retro_lenses` | `1`, `3` (an unquoted `3` is valid) | `1` | `/session-flow:retro` session mode (Phase 2, "Review lenses"; `3` runs three parallel lens subagents merged into one list before any CI lane scoring) | repository file over user option over default |
| `implementation_route` | `local`, `automation` | `local` | `/session-flow:workflow` (default mode step 3, after decompose; `automation` hands published items to the repository's automation lanes, except one that needs a local dependency) | repository file over user option over default |
| `transcript_scope` | `worktree`, `repo`, `all` | `worktree` | `/session-flow:find-handoff` (step 2, the transcript scan); `/session-flow:recall` (Steps 2 and 3) | narrowest wins (`worktree` < `repo` < `all`); an unset user option counts as `worktree` |
| `recall_report_kinds` | comma-separated issue types or labels | `Bug` | `/session-flow:recall` (Steps 2 and 5, the Still reported section) | repository file over user option over default |
| `recall_doc_paths` | comma-separated git pathspecs | `*.md` | `/session-flow:recall` (Steps 2 and 5, the postmortem search) | repository file over user option over default |
| `native_suggestions` | `on`, `off` | `off`, or before Claude Code 2.1.334 `on` | `/session-flow:audit-sessions`, `/session-flow:clean-stop`, `/session-flow:continue-in-background`, `/session-flow:handoff`, `/session-flow:orient`, `/session-flow:retro`: whether each suggests a Claude Code command only the person can run (`/export`, `/insights`, `/background`, `/fork`, `/subtask`, `/recap`). A run called with `--unattended` never suggests one and with the value `on` writes `Withheld suggestion (unattended): /<name>` instead (with `off` it writes neither) | repository file over user option over default |
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | `/session-flow:orchestrate` (imperative 3), `/session-flow:workflow pre-pr` (steps 2 and 7) and `/session-flow:retro` session mode (the `retro_lenses: 1` pass), through `lib/read-verification.sh` | repository file only, read from the default branch; no user option; a skill entry beats the plugin value; unlike the dropped-layer rule below, an invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](../../../docs/contracts/verification-level/README.md#resolution)) |
| `observer.skill_check`, `observer.improvement_check`, `observer.defer_kinds`, `observer.codify_threshold` | as the `observer_` user option of the same name (`defer_kinds` a YAML list) | the user option | the session observer's live checks, through `lib/observer-team.mjs` at session start ([observer.md](observer.md), "Repository layer"); the `## Observer guidance` section of `session-flow.md` beside the repository's `session-flow.yaml` is added to every check | repository file, read from the default branch, over user option over default; an invalid repository value is dropped |
| `extra_concern_dirs` | a YAML list of bare directory names (no `/` or `\`; not `.`, `..`, `.git`, `handoffs` or `running-retros`) | empty | `scripts/tidy_work.py`: `/session-flow:tidy-work` classifies each as a concern directory beside its built-in list | repository file only; no user option; adds to the run's `--extra-concern-dir` values, and an invalid entry is skipped |
| `compact_focus_enabled` | an unquoted `true` or `false` | `true` | `scripts/focus.py`: the compact-focus hook (PreCompact, and UserPromptSubmit on a typed `/goal`) and every `focus.py set` | user option over repository file over default ([hook enablement](../../../docs/contracts/hook-enablement/README.md#the-per-hook-setting)) |
| `resume_context_enabled` | an unquoted `true` or `false` | `true` | `scripts/resume_hook.py`: the resume-context hook (UserPromptSubmit on a pasted resume directive) | user option over repository file over default ([hook enablement](../../../docs/contracts/hook-enablement/README.md#the-per-hook-setting)) |
| `agent_brief_check_enabled` | an unquoted `true` or `false` | off until set to `true` | `hooks/agent-brief-check.mjs`: the agent brief-check hook (PreToolUse on `Agent`) | user option over repository file over default ([hook enablement](../../../docs/contracts/hook-enablement/README.md#the-per-hook-setting)) |
| `away_night_start` | `HH:MM`, machine local time | `21:00` | `/session-flow:step-away` (`bed` launch; the night window runs from here to the next report-by time) | launch words over user option over default |
| `away_report_by_workday` | `HH:MM`, machine local time | `09:00` | `/session-flow:step-away` (report-by time when the report day is not a day off) | launch words over user option over default |
| `away_report_by_day_off` | `HH:MM`, machine local time | `10:00` | `/session-flow:step-away` (report-by time when the report day is a day off) | launch words over user option over default |
| `away_days_off` | comma-separated three-letter weekday names | `Sat,Sun` | `/session-flow:step-away` (picks which report-by time applies) | user option over default |
| `away_watched_folders` | comma-separated folder paths; empty means the home folder | empty | `/session-flow:step-away` (the files-written scan; dot folders and git work trees are skipped) | user option over default |
| `away_orchestrate` | an unquoted `true` or `false` | `false` | `/session-flow:step-away` (runs every absence as an orchestrator that keeps only briefs, verdicts and state in its context; launch words such as "delegate", "orchestrate" or "no delegation" set it for one run) | launch words over user option over default |

`transcript_scope` bounds which project directories `/session-flow:find-handoff` and
`/session-flow:recall` read transcripts from, through `scripts/transcript_dirs.sh`. `worktree`
scans this worktree's directories, widens on a miss to the repository's other worktrees, and asks before reading any
other project's transcripts; unattended, it reports the miss instead of asking. `repo` starts with
every worktree of the repository and asks the same way. `all` widens to every project without
asking. This key does not follow the later-layer rule below: the narrower of the two layers wins,
and an unset or unrendered user option counts as `worktree`. A repository file can therefore
narrow a user's scan but never widen it, and a user who wants `all` sets it in their own option.

`recall_report_kinds` names the item kinds `/session-flow:recall` treats as an incident or a user
report when it lists reopened items, reverted fixes and repeat reports under Still reported. Each entry is read through the work-items label taxonomy: an entry matches an item of that native issue
type, or one carrying a label of that name or its `type:` label. `recall_doc_paths` names the git
pathspecs it searches for postmortems; the default `*.md` covers every tracked markdown file. In the
repository file, quote a value that starts with `*` or `[` or holds a colon followed by a space, for example
`recall_doc_paths: "*.md"` or `recall_report_kinds: "type: bug"`; `/session-flow:setup apply`
writes such a value quoted.

`/session-flow:step-away` passes each `away_*` value to `scripts/away.py start` as
`--setting <key>=${user_config.<key>}`, and the script treats a literal unexpanded placeholder or an
empty value as unset. The hooks read the same keys from their environment as
`CLAUDE_PLUGIN_OPTION_<KEY>`. These keys have no repository layer and no schema entry:
`docs/conventions/session-flow.yaml` does not set them.

`wip_commit` lets `/session-flow:handoff` make one local `chore(wip): <one-line state>` commit of
tracked changes, and only when the user asks in this session to pause. A handoff another skill
calls, one a hook suggests, one at a phase boundary and one run under `orchestrator` commit
authority never commit. The skill refuses the commit, and says why in the save-point, during a
merge, rebase, cherry-pick or revert, on a detached HEAD, on the default branch, with a file outside the work staged, and over a
partially staged path. It never skips commit hooks and never pushes. `false` keeps the handoff
from committing anything.

`compact_focus_enabled` turns the compact-focus hook on or off. `scripts/focus.py` owns the
per-session focus file `<plugin data>/focus/<session>.md`; the hook writes a typed `/goal`
condition into it and prints it before every compaction, manual or automatic, as instructions
for the summary. Off, the hook prints and writes nothing and `focus.py set` writes nothing. The
script resolves the key itself on every fire: the user's own value (`CLAUDE_PLUGIN_OPTION_COMPACT_FOCUS_ENABLED`,
or `--enabled` from a skill, where a rendered `true` counts as unset), when set, wins; otherwise the repository file decides, under the root
rule below; otherwise `true`. An invalid value in either layer is named on stderr and dropped.

`resume_context_enabled` turns the resume-context hook on or off. When a pasted resume prompt's
first line (or a `/goal` paste's last line) is the `Read @<handoff file>` directive and the file
exists, `scripts/resume_hook.py` adds [`resume.md`](resume.md) to that turn once per session:
raise due reminders, re-draft a flagged goal, read rate limits, reconcile recorded off-thread work,
continue, then re-arm recurring work. Its cost is one Python start on a prompt that holds
`-handoff-`; any other prompt stops in the node launcher. Off, the resumed session relies on the
directive's own clause to raise reminders and re-establish the Environment. The script resolves
the key as `compact_focus_enabled` does, from `CLAUDE_PLUGIN_OPTION_RESUME_CONTEXT_ENABLED`, and
records the resumed handoff in the focus file only while `compact_focus_enabled` is on. That record
is what keeps the injection to once per session: with `compact_focus_enabled` off, each matching
resume paste injects `resume.md` again.

`agent_brief_check_enabled` turns the agent brief-check hook on or off. Before each `Agent` spawn,
`hooks/agent-brief-check.mjs` reads `tool_input.prompt` and, when it finds no cue for one or more
brief parts `/session-flow:orchestrate` imperative 2 asks for, adds one advisory note naming them.
Its cues are keyword matches, so a part can be present in other words and still be named. It adds
no note when `tool_input.subagent_type` names a plugin agent (`<plugin>:<agent>`) and the prompt is
a labeled envelope: every non-blank line is a bare one-line `Label: value` field, at least three
of them. A bulleted, bold, fenced or wrapped line counts as prose. The hook treats such a prompt as
a contract dispatch whose agent definition carries the outcome gate, stop rules and return shape,
as discovery's dispatch envelopes do; it cannot read the agent's definition to confirm that.
Built-in agent types and prose prompts are always checked. A fork (`subagent_type: fork`) is
skipped, since it inherits the conversation. It never denies a spawn, and a non-`Agent` call passes
untouched. With
`HOOK_TELEMETRY_SINK` set, each verdict sends one
[hook-telemetry](../../../docs/contracts/hook-telemetry/README.md) envelope (`hook`
`agent-brief-check`) carrying the missing part ids and the prompt length, never the prompt, plus
`skipped: labeled-envelope` when the envelope rule withheld the note.
The hook resolves the key through `lib/hook-enabled.mjs`.

`resume` keeps a worker across related units, as imperative 4 of the orchestration brief says.
`respawn` gives each new unit (a fix round, a follow-up, a retry, the next queue item) a fresh
worker whose brief consolidates the original brief, every later directive, the prior worker's
report and its branch, and resumes the old worker only when the unit needs state that lives in it
and is costly to move: its checkout, uncommitted changes, or a running process. Under either
value, a worker is respawned after an interrupt, and every resume message restates the brief's
scope fence and standing constraints.

## Resolution

The reading skill resolves each key once, lowest layer first:

1. The default in the table above.
2. The user's option, rendered into the skill as `${user_config.<key>}`. A literal, unexpanded
   placeholder means the option is unset. A user value equal to the default reads as the default,
   since the two cannot be told apart.
3. The key in the repository's `docs/conventions/session-flow.yaml`, read with the plugin's copy
   of the shared reader, `skills/retro/scripts/parse-concern-value.sh`. A missing file or key
   leaves this layer unset. The reader prints nothing both for an absent key and for an empty
   one (`key:`), so a skill that reads `wip_commit`, `transcript_scope`, `retro_lenses`,
   `recall_report_kinds` or `recall_doc_paths` first
   runs `node skills/setup/scripts/setup-apply.mjs --check --root <git root>` from the plugin root.
   When it exits 1, a problem line naming the key marks the repository value invalid, and a
   parse-error line (`line <n>: ...`, no key named) marks every key in the file invalid; any other
   exit leaves the reader's output standing. A quoted boolean is a string, so
   `wip_commit: "true"` is invalid, and so is `wip_commit: yes`.

`/session-flow:find-handoff` runs `node scripts/transcript-scope.mjs '<rendered user option>'` from
the plugin root, which applies these rules to `transcript_scope` and prints the report line.

The later layer wins. The skill reports one line naming the resolved value and the layer that
supplied it, for example `worker_continuation: respawn (docs/conventions/session-flow.yaml)`. A
value outside the key's values in either layer is named with its file or option, the key and the
value, and that layer is dropped: a valid higher layer still wins, otherwise the key's default,
never a lower layer's value. An invalid value never stops the run.

**`transcript_scope` is the exception.** The narrower of the user option and the repository value
wins, an unset or unrendered user option counting as `worktree`. An invalid user option counts as
unset, so the result is `worktree`. An invalid repository value is named and dropped, and the key
resolves its default, `worktree`, not the user's value. The report line names the layer whose value
won, for example `transcript_scope: repo (user option; docs/conventions/session-flow.yaml says all)`.

**`compact_focus_enabled`, `resume_context_enabled` and `agent_brief_check_enabled` are the other exception.** A user option the user set wins over the
repository file, so a repository never turns a hook back on for a user who turned it off; the
repository file decides only while the user option is unset.

**Root rule.** The repository file is read only when the working directory's git root is neither
`$HOME` nor an ancestor of it. Otherwise the repository layer is skipped and the report line says
so. This is step 2 of the config-cascade resolution algorithm, applied in the skill text.

**Older releases.** A plugin release without a key has no option for it and ignores the repository
key, since unknown keys are inert, so it keeps its earlier behavior.
