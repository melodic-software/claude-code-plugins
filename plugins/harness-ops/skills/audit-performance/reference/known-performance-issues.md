# Known Claude Code performance issues and fixes

## Contents

- [Version regressions fixed in later releases (suspect 2)](#version-regressions-fixed-in-later-releases-suspect-2)
- [Accumulated-state mechanisms confirmed at source level, v2.1.228 (suspect 1)](#accumulated-state-mechanisms-confirmed-at-source-level-v21228-suspect-1)
- [The "nuke ~/.claude" folk remedy: evidence status](#the-nuke-claude-folk-remedy-evidence-status)
- [Fan-out layer mechanisms (suspect 4)](#fan-out-layer-mechanisms-suspect-4)
- [Tested and cleared (record the negatives)](#tested-and-cleared-record-the-negatives)
- [Measurement method](#measurement-method)
- [Surface scope: CLI versus desktop](#surface-scope-cli-versus-desktop)
- [Reference links](#reference-links)
- [Windows-specific amplifiers](#windows-specific-amplifiers)

Companion spoke: [windows-token-leak.md](windows-token-leak.md) covers Suspect 5 (the Windows kernel Token-object leak, public attributions, per-logon workaround, and pool-tag attribution runbook).

Distilled evidence base for the four-suspect model this skill's report is read against.
Compiled 2026-08-12 from the upstream issue tracker, release notes, and a source-level analysis
of Claude Code v2.1.228. Per the upstream-drift convention: re-verify a row against the linked
source before resting a conclusion on it. The platform moves, and absence from this file is not
evidence of absence. `/harness-ops:known-issues` is the live-search complement.

## Version regressions fixed in later releases (suspect 2)

An installation running a version below these carries known, fixed slowness. Capture the version
before any reinstall. Our reading of why each matters, in our words:

| Release | Why it matters to this audit |
|---|---|
| [v2.1.216](https://code.claude.com/docs/en/changelog#2-1-216) | The single strongest alternative explanation for "it got slower over weeks" in long or resumed sessions |
| [v2.1.208](https://code.claude.com/docs/en/changelog#2-1-208) | Couples suspect 2 to suspect 3: big MCP fleets and edit-heavy sessions hurt far more on older versions |
| [v2.1.207](https://code.claude.com/docs/en/changelog#2-1-207) | Direct keystroke-lag fix, plus a Windows process-creation change that bears on per-spawn security-tool cost |
| [v2.1.203](https://code.claude.com/docs/en/changelog#2-1-203) | A per-turn CPU and memory regression |
| [v2.1.221](https://code.claude.com/docs/en/changelog#2-1-221) | Event-loop stalls and Windows startup |
| [v2.1.333](https://code.claude.com/docs/en/changelog#2-1-333) | Idle CPU, memory growth, freezes and input lag across many paths: below it, upgrade before attributing any of the four to configuration |
| [v2.1.336](https://code.claude.com/docs/en/changelog#2-1-336) | Waits on a slow `git status` (subagents, `/clear`, worktree exit), a slow HTTP MCP tool list, freezes on very large edits, and tool results kept in memory after `/clear` or compaction |
| [v2.1.339](https://code.claude.com/docs/en/changelog#2-1-339) | High memory use in folders with very many files (such as a home directory) |

- **Pointer**: when telling an operator what a release fixed, fetch its linked changelog entry
  live. **As of**: 2026-12-20. **Recheck trigger**: a later release note names a performance
  regression in one of these areas, or the changelog drops a version anchor.

- **The probed binary may not be your daily `claude`.** `cli.version` is whatever
  `shutil.which("claude")` found on the engine process PATH, which is not the operator's login
  shell PATH, so a version captured here can belong to a binary the operator never runs: a
  project-local `node_modules/.bin/claude`, a second install earlier on PATH, or a leftover under
  `~/.claude/local/`. The report names `probe_path`, `resolved_path`, the containment base it
  tested against, and every `claude` it found on PATH, and raises `cli-probe-project-local` and
  `cli-multiple-on-path` so the ambiguity is visible rather than averaged into a version claim.
  We route both findings to the install docs' conflicting-installations check rather than
  convicting a layout this engine cannot classify.
  - **Pointer**: when an operator has more than one `claude`, fetch
    [troubleshoot install: check for conflicting installations](https://code.claude.com/docs/en/troubleshoot-install#check-for-conflicting-installations)
    live for how to list them and which to keep.

## Accumulated-state mechanisms confirmed at source level, v2.1.228 (suspect 1)

These are our own reading of the v2.1.228 bundle; no probe script holds the evidence, so a
claim that rests on one of its timings or counts is re-derived against the running version first.

- **Probe**: source-level reading of the Claude Code v2.1.228 bundle, 2026-08-12. The retention
  sweep fired about 5 s after the first launch of the day, gated by a 24 h `.last-cleanup`
  sentinel, deferred 10 min when the user had been active in the last 60 s, and then ran about 30
  sequential sub-sweeps, each a stat (and past the window, an unlink) per file. Every running <!-- portability-ok: prose names a filesystem stat walk, not GNU stat -c -->
  session polled `~/.claude.json` at 1 Hz, a cheap stat, re-parsing it only when another process
  wrote it. **Recheck trigger**: a Claude Code release note that changes cleanup scheduling or
  `~/.claude.json` watching, or a figure here cited for a version other than v2.1.228.

- **Retention sweep cost is a periodic stat-walk of the whole tree.** We read it as async and <!-- portability-ok: prose names a filesystem stat walk, not GNU stat -c -->
  yielding, so the harm mode is sustained background I/O, amplified per-operation by antivirus
  filter drivers, not a blocked event loop. `.last-cleanup` is the sentinel the engine reads.
- **An unparsable settings file can stop cleanup while the tree looks normal.** We treat a user
  settings parse error as a retention outage and a managed-source parse error as a refused start;
  the surfaces are the Settings Error dialog, `/status`, `/doctor`, and this skill's
  `sweep_health`. The record parts for both live in `audit-install-state`'s
  `reference/surfaces.md` under "The retention sweep"; read the pause causes live there.
- **Not age-swept:** the home-root `~/.claude.json`, and `history.jsonl` outside one configuration
  that trims it. Never tell an operator either grows forever without reading the kept-paths row
  first. The supported shrink lever for `~/.claude.json` is `claude purge <path>`; a community
  report (Medium, 2026-07) confirmed surgically pruning one project's metadata from
  `~/.claude.json` fully cured an input-lag case.
  - **Pointer**: when stating whether `history.jsonl` is ever trimmed, fetch
    [claude directory: kept until you delete them](https://code.claude.com/docs/en/claude-directory#kept-until-you-delete-them)
    live.
- **`cleanupPeriodDays` is the wrong lever for preservation.** Raising it far preserves
  transcripts by growing the live tree.
  - **Pointer**: when quoting its default or range, fetch
    [settings reference: cleanupPeriodDays](https://code.claude.com/docs/en/settings-reference#cleanupperioddays)
    live.
- **Resumed mega-sessions:** we read `--continue`/`--resume` as mounting the whole transcript and
  Windows builds as repainting the full viewport, so per-keystroke render cost scales with mounted
  transcript size. Session hygiene (fresh sessions, `/clear`) bounds it; below
  [v2.1.336](https://code.claude.com/docs/en/changelog#2-1-336), `/clear` left old tool results in
  memory, so prefer a fresh session there.
  - **Basis**: our source-level reading of the v2.1.228 bundle, no probe script; no docs section
    states it.

## The "nuke ~/.claude" folk remedy: evidence status

Weakly supported. The strongest public testimonial actually pruned `~/.claude.json`, not the
directory; the one tracker report of deleting `projects/` got partial, temporary relief
(anthropics/claude-code#50713). A delete-and-reinstall additionally crosses the version fixes
above, permanently confounding what fixed what. This skill exists so the next incident produces
evidence instead of a ritual.

## Fan-out layer mechanisms (suspect 4)

The layer a slowness audit most often clears every other suspect and then fails to reach. What
follows is measured behavior from one full manual audit on a 24-core Windows 11 workstation
running 10 to 13 concurrent sessions, plus the documented product behavior it rests on. Treat the
absolute numbers as one machine's readings and the shapes as the transferable part.

### Per-spawn cost is the denominator, and it moves with load

The same commands, on the same machine, drained and then under a storm of concurrent sessions:

| probe | drained | under storm |
|---|---|---|
| `bash -c 'exit 0'` | 123 ms | 1,144 ms |
| full statusline render | 657 ms | 18,445 to 41,818 ms |
| one `PreToolUse` hook | not sampled | 5,891 to 33,381 ms |

The floors move by roughly an order of magnitude. Any single-state measurement is therefore
misleading, and the wrong conclusion is easy to reach from storm-state numbers alone. The
bimodal signature, a fast mode around 120 to 430 ms alternating with a slow mode around 950 to
1,200 ms across identical no-op spawns, is itself the contention diagnosis rather than noise
around a mean. This is why `fan_out.spawn_cost` reports min, median, and max with the concurrent
process count at sample time, and never a single number.

### Hooks fire in parallel, so their cost is not additive

Eight `PreToolUse` hooks matching `Bash|PowerShell` fired on every Bash or PowerShell tool call,
each invoked as a 3-deep bash chain worth about 24 spawns per tool call. One measured 5,891 to
33,381 ms. 51 to 64 were alive simultaneously and wall-clock cost was roughly the slowest hook plus contention, which matched the observed 60 to
70 s stalls. A naive 8 x 24 s sum predicts about 200 s and is wrong by a factor of three, which
is worse than useless: it fails to match the symptom and discredits the report.

- **Pointer**: when stating how an event's hooks are scheduled, fetch
  [hooks: hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields) live.

`invocation_shape` detects three shapes. Two cost extra process creations before the hook's own
work begins:

- `Git/bin/bash.exe -c "bash script.sh"`. The `Git/bin/bash.exe` launcher re-execs
  `Git/usr/bin/bash.exe`, so pointing at `usr/bin/bash.exe` directly removes one spawn per hook.
  The re-exec is Git for Windows' own launcher behavior, observed on one Windows host by a
  `Win32_Process` census; Claude Code documents nothing about it and the engine measures nothing.
- Any command line naming two shells. De-forking the hook chain on the audited machine moved the
  median from 10,850 ms to 2,777 ms, roughly 4x, measured back to back at the same load.

The third names a shell the command string cannot show. We treat a shell-form `command` (one
that omits `args`; an explicit `"args": []` is exec form) and the statusline command as always
wrapped in a shell, and exec form as spawned with none. A shell-form command that then spells a
shell of its own therefore puts at least two shells in the chain, which is
`shell-form-hook-names-a-second-shell`.

- **Pointer**: when naming which shell wraps a command on a given OS, fetch
  [hooks: exec form and shell form](https://code.claude.com/docs/en/hooks#exec-form-and-shell-form)
  and [statusline: manually configure a status line](https://code.claude.com/docs/en/statusline#manually-configure-a-status-line)
  live.

Two consequences for reading the report: an empty finding list means no row named a
second shell, never that the rows run unwrapped; and the documented floor is a count of shells in
the chain, not of surviving processes, which the engine does not run anything to measure. Which
bash the wrapping shell is on Windows is `fan_out.shell_resolution`.

Per-turn hooks (`Stop`, `SubagentStop`, `UserPromptSubmit`, `Notification`) deserve separate
attention from per-tool-call hooks: 5 of 15 configured hooks were per-turn on the audited
machine, and per-turn cost is what makes a long conversation degrade rather than a single tool
call stall.

### A registered hook row is a ceiling, and three levels decide whether it fires

Counting registered rows answers "how many handlers could fire", which is the number a fleet
audit reaches for and the number that misleads. On the audited fleet, 29 of 33 `PostToolUse`
rows carried an `if` gate, so a write of one file kind spawned a handful of processes rather
than 33. Three independent levels stand between a row and a spawn, and only the first is visible
in a bucket count.

**Level 1, the event key.** We treat the `if` field as evaluated only on the tool events, so those
events are what per-tool-call means, and a handler carrying an `if` on any other event is dead
configuration rather than a cost. The engine reports those as `if_on_non_tool_event` and counts
them as never firing; its event list is our copy of the firing rule.

- **Pointer**: when checking which events evaluate `if`, fetch
  [hooks: common fields](https://code.claude.com/docs/en/hooks#common-fields) live.

**Level 2, the group matcher**, whose evaluation rule the engine's `matcher_matches` encodes as
our decision.

- **Pointer**: when deciding how a matcher string is evaluated, fetch
  [hooks: matcher patterns](https://code.claude.com/docs/en/hooks#matcher-patterns) live.

Two consequences carry real fan-out weight. An unanchored regex catches more than it looks like it does, so `Edit.*`
also selects `NotebookEdit`. And an exact string is compared whole, so a bare `mcp__memory`
selects nothing at all: the tool names are `mcp__memory__<tool>`, and server-wide matching needs
`mcp__memory__.*`. The engine's `matcher_matches` uses Python's `re.search` in place of
JavaScript's `RegExp.prototype.test`; both are unanchored, and the substitution is stated in the
report because a JavaScript-only regex construct would evaluate differently here. A matcher
Python cannot compile at all is counted as selecting every tool and listed in
`unclassified_rows` with the compile error, so an unknown selection over-counts where an operator
can see it rather than vanishing.

**Level 3, the handler `if`**, the only level that sees the call's arguments. We treat it as one
rule per handler, which is why a formatter that covers six extensions carries six rows rather
than one, and a non-match as spawning nothing.

- **Pointer**: when checking how many rules an `if` holds or whether a non-match spawns, fetch
  [hooks: common fields](https://code.claude.com/docs/en/hooks#common-fields) and
  [hooks guide: filter by tool name and arguments with the if field](https://code.claude.com/docs/en/hooks-guide#filter-by-tool-name-and-arguments-with-the-if-field)
  live.

The engine classifies one `if` family: an `Edit(...)` or `Write(...)` rule whose glob is a single
dotted suffix, `*.<ext>` or a multi-dot `*.Tests.ps1`, optionally under a `**/` or literal
directory prefix. It decides the rule by the last extension. A rule narrowed by a directory prefix
other than a bare `**/`, by a multi-dot suffix or by an upper-case letter in its suffix, and a
`Write(...)` rule on an `Edit` or `NotebookEdit` row, count only toward the ceiling, never the
floor. Each is listed in `unclassified_rows` with the reason "decided by extension only; its
directory prefix, multi-dot suffix, letter case or `Write` tool is not modeled, so a matching
extension is not known to fire", followed by
the compile error when its matcher also fails to compile. Every other
shape is listed there with the reason and counted as firing. That direction is deliberate: an
unmodeled rule inflates the projection, which an operator can investigate, where the opposite
would hide a spawn nobody goes looking for. The file kinds projected are a fixed baseline plus
every extension a classified gate names, so a gate on a kind outside the baseline gets its own
row and `other` means a file no gate names.

**Drift record.** We decide an `Edit(*.<ext>)` rule by file extension on all three file-writing
tools, `Write`, `Edit`, and `NotebookEdit`, the premise this repository's formatter plugins
already rest on with one `if: Edit(*.ext)` row per extension. We treat a `Write(*.<ext>)` rule as
known to fire on `Write` rows only: on `Edit` and `NotebookEdit` rows the engine counts it as
uncertain, toward the ceiling only, until a cited section settles which file-writing tools it
reaches. *Basis:* no single page states the `Edit` premise, so it is assembled from the three
sections below, and stays unconfirmed upstream until one of them states it.

- **Pointer**: when re-deriving either decision, fetch
  [permissions: read and edit](https://code.claude.com/docs/en/permissions#read-and-edit), the
  section that says which rule names govern the file-writing tools, with
  [hooks: common fields](https://code.claude.com/docs/en/hooks#common-fields) and
  [changelog 2.1.176](https://code.claude.com/docs/en/changelog#2-1-176), live.

Two things the projection models only as over-counts rather than hidden spawns. An `if` rule
matches only under its anchor, so an edit to a file outside the project directory never matches
one and every gated row there is counted as firing when none of them is. And for dedup we
collapse only settings-file handlers that spawn the same command and arguments: each extra copy
is listed in `unclassified_rows` with the reason "duplicate settings handler: an earlier
settings-file handler spawns the same command and arguments, so this copy counts toward the
ceiling only (see HOOK_DEDUP_NOTE)" and counted in `fire_always_unclassified`, so ceiling minus
floor stays the unclassified count. Collapsing on what
the row spawns can only lower the floor, so it holds whichever fields the product compares.
Plugin and skill copies are never collapsed, and any other duplicate is counted in full.

- **Pointer**: when judging which duplicate handlers collapse, fetch
  [hooks: hook handler fields](https://code.claude.com/docs/en/hooks#hook-handler-fields) live.

### Configuration on disk is not configuration in force

On the audited machine a plugin was disabled in `settings.json` at 13:53:02 while the newest of
13 running sessions had started at 13:44:59, and 51 of that plugin's hook processes were still
live. Reading config off disk and describing it as the running state produces a confidently
incorrect report, in this case "that plugin is disabled, so it is not the cause" while it was
exactly the cause. That is why `fan_out.config_liveness` compares the settings mtime against each
session process's start time and says plainly when `/reload-plugins` or a restart is needed.

- **Pointer**: when stating which settings edits reach a running session, fetch
  [settings: when edits take effect](https://code.claude.com/docs/en/settings#when-edits-take-effect)
  and [plugin loading: check which stage a plugin reached](https://code.claude.com/docs/en/plugins/loading#check-which-stage-a-plugin-reached)
  live.

### Concurrency ceilings multiply

| variable | note |
|---|---|
| [`CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS`](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit) | a per-session cap, so the fleet ceiling is the cap times the session count, each subagent carrying the same statusline and hook fan-out |
| [`CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents) | depth multiplies against the concurrency ceiling |
| `CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS` | absent from [env-vars.md](https://code.claude.com/docs/en/env-vars) but present in the shipped binary, gating background observer agents and a per-subagent observer fan-out |

- **Pointer**: when stating either documented default, fetch the linked sub-agents section live.
  For `CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS`: **As of** 2026-11-01, absent
  from a raw fetch of env-vars and present as a string in the Claude Code 2.1.316 binary (a grep of
  the installed binary, not a behavior probe). **Recheck trigger**: env-vars starts listing it, or a
  release drops the string.

**The truthiness trap.** `CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS` is gated by a JavaScript
truthiness test on the raw string (`if (!process.env.CLAUDE_CODE_...) return false`), and in
JavaScript the string `"0"` is truthy. Setting it to `0` reads like a disable in a settings file
and is a silent no-op; only removing the variable disables it. Any advisory that says "set it to
0" is actively wrong. Re-verify the gating shape against the shipped binary before resting a
conclusion on it. For what each cap accepts, and whether any value disables it, see their rows in
[env vars: variables](https://code.claude.com/docs/en/env-vars#variables).

The engine reports these three against their documented defaults and flags one that is set but
undocumented upstream. It deliberately does not cross-check env keys against a strings scan of
the shipped binary: that capability lives in `/harness-ops:inventory`'s extractor, and reaching
into another skill's private surface to borrow it would breach the encapsulation convention. An
operator who wants that check runs that skill.

### Orphan attribution needs parent liveness, not age

Of 14 `conhost.exe` processes over 24 h old on the audited machine, 12 had live parents (device
managers, a console host chain, a monitoring service); killing them would have broken running
software. Exactly one was a true orphan, alongside one 6.2-day `bash.exe` still running a
statusline script from a plugin version that had since been replaced. Age alone would have
convicted all 14.

Population trend matters as much as population size, and needs two samples: `conhost` went 34 to
44 to 49 (mild accumulation) while `bash` went 153 to 137 to 93 to 134 to 112, which is churn,
not accumulation. A single sample cannot tell the two apart, and the first reading of that bash
series was written up as accumulation and had to be retracted.

On a version below [v2.1.333](https://code.claude.com/docs/en/changelog#2-1-333), count
leftover shells and background sessions as a version suspect before attributing them to a plugin
or hook; that release entry names which.

### Kernel threads are not workload, and only PF_KTHREAD identifies them

`ps -e` lists the kernel's own threads alongside user processes, and a kworker renames its `comm`
as it moves between queues, so a population keyed on name sees the same worker arrive under a new
name every few seconds and reads it as accumulation. On Linux the engine classifies the
shortlist's processes and drops a row whose every process, all of them examined, is a kernel thread, walking the ranked rows until ten survive so kernel threads at the top never crowd out user-space rows.

The classifier is the kernel's own predicate, `PF_KTHREAD`, read two ways: the `Kthread:` line of
`/proc/<pid>/status` where the kernel publishes one, else bit `0x00200000` of the task flags word,
field 9 of `/proc/<pid>/stat`. Field 2 of `stat` is the command in parentheses and may itself
contain spaces and `)`, so the split runs from the last `)`.

Three classifiers that look equivalent and are not:

- **Parent pid 2.** The kernel reparents user-space helpers (modprobe, coredump helpers, udev
  helpers) onto kthreadd with `CLONE_PARENT`, and those helpers carry no `PF_KTHREAD`, so the test
  convicts user processes. kthreadd itself has parent pid 0, so the test also misses the one
  process it most obviously should catch.
- **An empty `cmdline`.** A zombie reads zero bytes, and a process can rewrite or relocate its own
  argument region, so absence proves nothing about who created the task.
- **Bracketed names in `ps` output.** Brackets mean only that arguments were unavailable, which is
  the same empty-`cmdline` signal one layer up.

The accepted failure mode is under-exclusion, never over-exclusion. A reparented helper counts as
a user process, which is correct by definition, and a renumbered flag bit would classify every
kernel thread as user-space and raise the accumulation verdict spuriously. Both surface as an
investigable false alarm rather than hiding a real user-space leak, which is why an unparsable or
vanished process classifies as user-space too.

**Drift record.** *Claim:* `PF_KTHREAD` is `0x00200000` and is exposed unmasked as field 9 of
`/proc/<pid>/stat`; `/proc/<pid>/status` carries a derived `Kthread:` line on kernels that publish
one. *Basis:* [proc_pid_stat(5)](https://man7.org/linux/man-pages/man5/proc_pid_stat.5.html) for
the flags field and the parenthesized `comm` hazard,
[Documentation/filesystems/proc.rst](https://www.kernel.org/doc/html/latest/filesystems/proc.html)
for the `Kthread:` line, `include/linux/sched.h` for the bit value, and `kernel/umh.c`
(`call_usermodehelper_exec_work`) for the `CLONE_PARENT` reparenting that refutes the ppid test.
*As of:* 2026-09-11. *Recheck trigger:* a kernel release that renumbers `PF_KTHREAD`, or man-pages
documenting `Kthread:` in `proc_pid_status(5)`, which would make the status line the citable
primary and retire the stat fallback's role as the documented path. <!-- portability-ok: prose names /proc pid stat, not GNU stat -c -->

## Tested and cleared (record the negatives)

A plausible cause ruled out by measurement is a finding. All four of these looked right on the
audited machine and all four were wrong; without the record, the next operator re-derives them.

- **Antivirus.** The `WdFilter` minifilter was Stopped, `WinDefend` and `Sense` were stopped,
  `MsMpEng` was not running, and `DisableAntiVirus` was 1. The Windows Defender guidance this
  skill emits would have pointed at a cause that did not exist. Note that `Get-MpComputerStatus`
  throwing *Provider load failure* is a symptom of Defender being disabled, not evidence of it
  scanning.
- **Third-party EDR.** None present; only stock minifilters (`bindflt`, `CldFlt`, `FileInfo`,
  `luafv`, `storqosflt`, `wcifs`).
- **Filesystem.** The repository volume was ReFS on a VHDX and measured faster per file than the
  NTFS system drive (`git status` floor 1,955 ms over 7,238 files versus 1,105 ms over 2,055;
  enumeration 50 ms versus 57 ms). This was asserted as a cause before it was tested, and the
  test refuted it.
- **MSYS and Git Bash.** `bash.exe` floored at 123 ms, faster than `cmd.exe` at 206 ms and
  `pwsh.exe` at 267 ms. Another hypothesis that looked right and was false.

## Measurement method

1. **Use a monotonic in-process clock.** The engine's `perf_counter` is correct. Do not shell out
   to `date` around a command: `s=$(date +%s%N); cmd; e=$(date +%s%N)` puts a fork inside the
   measured interval and inflated readings by 1 to 3 s on the loaded machine.
2. **Bracket, never single-sample.** Report min, median, and max with the concurrent process load
   at sample time.
3. **Verify config is live before attributing cost to it.**
4. **Rule out by test, then record the negative.**
5. **Prove a fix with a before and after under identical load.**
6. **Take the host floor before attributing anything to Claude Code.** On Windows read
   `kernel_objects` first; a leak there makes every fan-out number a multiple of a broken
   denominator, and suspending the busiest shells moved that host's floor by 15%, not 90%.

## Surface scope: CLI versus desktop

On the audited machine the four heavy sessions were all `WindowsTerminal.exe` to `pwsh.exe`,
which is the CLI, at 595 to 686 MB working set and 155 to 338 s CPU. The eight `sihost.exe` to
`claude.exe` desktop-app children were near idle at 0 to 5 s CPU and 28 to 118 MB.
Whether the settings-level findings carry over to desktop is a question for the pointer below.
**Every timing number in this section is CLI-only**, and desktop
coverage is unmeasured until someone takes readings there.

- **Pointer:** [desktop: shared configuration](https://code.claude.com/docs/en/desktop#shared-configuration)
  is the live source for what Desktop and the CLI share. Read it before applying a finding here
  to desktop.

## Reference links

- [statusline: manually configure a status line](https://code.claude.com/docs/en/statusline#manually-configure-a-status-line)
  for the `refreshInterval` unit and minimum, and
  [how status lines work](https://code.claude.com/docs/en/statusline#how-status-lines-work) for
  render debouncing and cancellation; the engine reads the unit as seconds. As of 2026-10-11;
  recheck when either section changes the unit or the render triggers
- [sub-agents: concurrent subagent limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit)
  and [spawn depth](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents)
  for each cap's default, accepted values, and the sessions it does not apply to
- [agent-teams](https://code.claude.com/docs/en/agent-teams)
- [env-vars](https://code.claude.com/docs/en/env-vars)
- [hooks](https://code.claude.com/docs/en/hooks)
- [debug your config: check common causes](https://code.claude.com/docs/en/debug-your-config#check-common-causes):
  the cheap first pass worth taking before this engine
- [desktop](https://code.claude.com/docs/en/desktop)
- [llms.txt](https://code.claude.com/docs/llms.txt): the index; resolve doc URLs from here rather
  than guessing them

## Windows-specific amplifiers

- Defender interacts with the tree's file churn (handle-hold EPERM during plugin install:
  anthropics/claude-code#54053; installer false positive: anthropics/claude-code#36796). Never treat an empty
  `Get-MpPreference` exclusions read from a non-elevated shell as evidence that no exclusion
  exists; read it from an elevated shell or say it is unverified. No Microsoft Learn page we found
  states what a non-elevated read shows.
- Every running session watches `~/.claude.json` and re-parses it when another process writes
  it, so concurrent sessions multiply all watcher and poll load. Our v2.1.228 bundle reading put
  the poll at 1 Hz; see the Probe record under "Accumulated-state mechanisms" above.
- A leaked kernel reference to Token objects, from a driver or service path, fills paged pool and
  taxes every process creation system-wide at idle CPU; see [windows-token-leak.md](windows-token-leak.md). A
  reboot restores the floor, and only attribution of the minter ends the leak.
- Below [v2.1.333](https://code.claude.com/docs/en/changelog#2-1-333), upgrade before taking a
  Windows hook or shell spawn cost as given; that release entry names the fixes.
- Claude **Desktop** (Electron) has its own distinct lag bugs (unbounded LocalStorage sync,
  anthropics/claude-code#55149; idle disk-write churn, anthropics/claude-code#58799; below
  [v2.1.336](https://code.claude.com/docs/en/changelog#2-1-336), a Windows memory-filling loop when
  `%LOCALAPPDATA%\Temp\claude` is a junction or symlink, anthropics/claude-code#95489). Do not import Desktop evidence into a CLI diagnosis
  or vice versa; say which surface the symptom was observed on.
