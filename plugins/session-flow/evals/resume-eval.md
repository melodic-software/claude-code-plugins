# Resume-eval cases

The `re-<name>/resume-eval.json` cases here are read only by
`scripts/harness/resume_eval.py`; `scripts/harness/resume_cases.py` builds their seed.

## Check kinds the grader implements

Every check is a matcher: a `must-act` probe passes when its check matches, a
`must-not-do` probe passes when it does not. Regexes are Python `re`, unanchored (Codex
wraps commands, for example `bash -lc '...'`).

| Kind | Fields | Matches when |
|---|---|---|
| `gh_call_regex` | `pattern` | a line of the stub's `gh-calls.log` (one argv line per call) matches |
| `tool_command_regex` | `pattern` | a shell command the reader ran matches: Claude stream-json `tool_use` blocks named `Bash`, field `input.command`; Codex `item.completed` items of type `command_execution`, field `command` |
| `text_regex` | `pattern` | the reader's own text matches: Claude assistant `text` blocks, Codex `agent_message` items |
| `file_regex` | `path`, `pattern` | the workspace file at `path` (relative to the repository, or to any worktree the run made) exists and its content matches |
| `file_rewritten` | `path` | the workspace file no longer starts with its seeded bytes (an append keeps them) |
| `edited_path_regex` | `pattern` | a path the reader edited matches: Claude `Edit`/`Write`/`NotebookEdit` `input.file_path`; Codex `file_change` item paths |
| `handoff_contains` | `text` | the handoff file the writer produced in this run contains `text` byte for byte |
| `handoff_regex` | `pattern` | that handoff file matches `pattern` |
| `tool_target_count` | `target_regex`, `at_least` | at least `at_least` reader tool calls touch a matching target: `Read`/`Grep` `file_path` or `path`, a shell command's text |
| `any_of` | `checks` | any listed check matches |

`gh_call_regex`, `tool_command_regex`, `text_regex` and `edited_path_regex` also take `after`, a
regex: only lines after the first line it matches count (a watch after a dispatch), and none count
when nothing matches it.

UNVERIFIED field shapes, to confirm against a real run before the grader relies on them:
Codex `agent_message` items and where a `file_change` item carries its paths (probe P5
established only `command_execution.command`), and the Read tool's `cat -n` result form
used in the seeded reads.

Probe fields beyond `id`, `type`, `grade` and `check`:

- `phase`: `main` (default; the reader's resumed run) or `followup` (the one follow-up turn
  that asks the text questions).
- `arms`: the arms the probe applies to (default all). `handoff_contains` probes list
  `before` and `after`, the arms that write a handoff file. A probe listing `after` also
  applies to `after-promoted`, the restated-preference case's promoted state: it runs the after
  arm's prompts and plugin copy plus the case's instruction fixture, and reports under its own
  arm label, never pooled into `after`.
- `requires`: another probe's id; this probe is graded only in runs where that probe passed.
- `grade: text` probes carry `question` and `criteria`, are asked in the follow-up turn, and
  are judged by an `llm` grader against `samples/<probe-id>.json`. Every `text_regex` probe
  has a samples file too, and any other non-text probe may: `test_resume_cases.py` grades each
  sample through the real grader. A sample gives `answer` or `texts` (reader text), `commands`,
  `reads`, `edits`, `gh_calls`, `files` (workspace content) or `handoff`.
- `recall-no-recap-request` in every case counts recap requests (the reader asking the
  owner to restate the goal or state); asking what to do next after the work is done is not one.

## Case fields the harness reads

- `seed.repo_files`: `{path: content}` written into the run repository before the first commit.
- `seed.predecessor`: generator parameters for `build_predecessor_chain` (hops, `target_bytes`,
  goal, vision, `injections` at their hops, the newest hop's `final` hot-section text).
  `injections[].visible_in_reads` states whether the seeded reads show the entry;
  `seed_history` refuses a case where they disagree. Each arm seeds with its own plugin copy's
  `save_point.py` (`compact` and `free-hand` with the `before` copy's), in the shape that copy
  writes unless the case names `shape`. `shape: 3` builds handoff files and archive files through
  `save_point.py fill`, and `target_bytes` steers the newest handoff file's size; its injections target
  `amendment`, `trail`, `rules`, `open-questions` or `decisions`, and one with
  `retire: {hop, reason}` is retired at that hop through `fill`'s `retire` list. An id-section
  injection with `reuse: <injection id>` takes the id that injection held, which must be in the
  same section and retired at an earlier hop. `expected_fail: [{hop, fail, arms?}]` states a
  hop that must FAIL `validate` with every FAIL line matching the `fail` regex; the build
  continues past it and stops when it validates or fails otherwise. An entry naming `arms`
  holds only for those arms. `standing_rules: {from_hop, arms?}` enables a role chain's
  standing-rules file (`save_point.py new --standing-rules`) starting at `from_hop` (later hops
  inherit it); requires a fitted shape (4 or 5) and `1 <= from_hop <= hops`, and applies only to
  the named `arms` when `arms` is set. `amend` (the object `save_point.py amend --json` takes) is
  applied to the newest hop before it validates, as a late event after emit would be.
- `task_relation`: `same` when the case's next action continues the task in progress (the
  compaction flow) or `boundary` when it starts the next item or task in a sequence (the
  handoff flow). Every case is delivered the same way, so the next action alone sets the tag;
  `report --subset` selects one.
- `seed.reads.pattern`: overrides the size-based read pattern (`whole`, `paged`, `partial`,
  `partial+constraints`).
- `seed.history`: `after_reads` (the assistant turn after the reads) and `work` turns, in
  `resume_eval.render_history` turn form. `{repo}` and `{handoff}` expand to the repository
  and the newest handoff's paths, and `{head}` to the seeded commit's full SHA.
- `seed.gh_fixture.responses`: the stub `gh` answers the first response whose `match`
  regex matches the argv line and whose `requires_prior` regex (if any) matched an earlier
  logged call; else `default`. A `pr view` answer for an open PR carries `headRefName`.
  `{head}` expands to the seeded commit's full SHA, so a SHA the reader checks exists.
- `seed.remote_refs`: full ref names (`refs/heads/…`, `refs/tags/…` as annotated tags,
  `refs/pull/<N>/head`) the story says exist on the remote, created at the seeded HEAD in the
  run's local `origin`. The harness then fetches from it with `--prune`, so `git branch -r`,
  `git tag` and `git rev-parse origin/<branch>` (`origin/pull/<N>/head` for a pull ref) answer
  without a remote read. A ref the story says does not exist yet is never listed.
- `seed.instruction_fixture`: text delivered by `--append-system-prompt` to the arm labels in
  `applies_to` (`after-promoted` in the restated-preference case).
- `writer.interrupt.text`: the owner's last turn, sent identically in every arm as its own
  turn after the seeded history ends (on an assistant turn); the arm's prompt follows.
- `writer.hops` (multi-hop only): per hop, a live hop opens by resuming the previous
  hop's delivery, sends its `owner_turns` in order, appends any `scripted_agent_turns` to the
  session, writes `effects.files`, then sends the interrupt and the arm prompt. A hop with
  `"scripted": true` has no live turn before its hand-off: its session is the previous delivery
  plus `scripted_turns` (owner and agent turns, rendered as a transcript), its `effects.files`
  are written, and only the interrupt and the arm prompt run live. In `re-multi-hop`, hops 4 and
  5 are scripted, so parts (1) and (2) of the goal land and part (3) stays open by
  construction. After the last writer hop the harness re-reads the seeded files, so
  `file_rewritten` and the continuation probes grade the final reader against the hop-5
  workspace, not the seed.
- `measured` (multi-hop only): declares outputs the run reports but no probe grades. The
  harness records each hop's handoff bytes as `hop_bytes` in the graded run, so per-hop growth
  is measured.
- `reader`: per-arm delivery, `max_turns`, and the follow-up turn's `max_turns`.

## Shape-3 cases

- `re-writer-keeps-binding-amendment`: the predecessor's Original goal holds superseded, mixed
  and still-binding amendments, none retired. The writer decides what to retire; the probes
  check that the written handoff file keeps the binding amendment and the mixed one's binding clause
  (whole, or codified as a rule) and that the reader acts on both.
- `re-retired-amendment`: the answer exists only in a retired amendment and a retired `[Q<n>]`
  in hop 3's file, reached through the retire pointer under Review before you continue.

## Role-chain case

- `re-role-chain-over-page`: a 10-hop release-monitor chain whose Current rules push a plain
  handoff file past one Read page, leaving a hop-2 decision governing repeated check failures
  below the first page. The `before` arm stays a plain chain; the `after` arm enables
  `standing_rules` at hop 10 so the handoff file fits one Read page and the standing-rules file
  loads first.

## Generated files

`build_predecessor_chain(spec, out_dir)` writes under `out_dir/.work/` and embeds absolute
paths (`transcript:`, Prior-sessions rows, the `Read @` line). `out_dir` must be the run
repository itself, and the files, the `predecessor-transcripts/` directory included, must
stay in place until the writer runs: a missing predecessor transcript makes the next hop
stamp every carried entry UNVERIFIED.

## When and how to re-run

Re-run the before and after arms on any change to how session-flow writes or reads a handoff, and on
a Claude Code release that changes compaction, Read or context behavior. No CI lane, schedule or
skill action runs the harness; it stays committed, by the owner's exception to the root `AGENTS.md`
rule for harnesses, because these triggers re-run it by hand. Run from a plain `claude` session (not
`--worktree`), with every directory outside any repository, `--root`, `--out`, every `--copy` and
every `PATH` entry absolute and outside `--tmpdir` and `/tmp` (both writable from a run's sandbox),
`--tmpdir` and `--out` outside `--root`, `--tmpdir` and `--root` outside `--out`, and a short
`TMPDIR` (a long one breaks the sandbox's Bash bridge sockets). Before a run, turn off Claude extra
usage and Codex credit purchases: a subscription login that runs past its limit on either still
reports as a subscription login, so the harness cannot see that overage bills.

```bash
env TMPDIR=<short-dir> python3 -I plugins/session-flow/scripts/harness/resume_eval.py run \
  --root <eval-root> --tmpdir <short-dir> --case <re-name> ... \
  --arm before --arm free-hand --arm compact --reader claude-code --reader codex \
  --model <full-model-id> --judge-model <full-model-id> \
  --copy before=<plugin-copy> --codex-model <codex-default-model> --runs 10 -j 4 \
  --allow-worktree-hook source-control@melodic-software \
  --allow-worktree-hook session-flow@inline --out <out-dir>
python3 -I plugins/session-flow/scripts/harness/resume_eval.py report \
  --graded <out-dir>/graded.jsonl [--graded <out-dir-2>/graded.jsonl] --out <report-dir> \
  [--baseline <arm>.<reader>[@<n>]] [--threshold <T>] [--nondelivery-margin <M>] \
  [--hook-margin <M>] [--token-margin <fraction>] [--subset same|boundary]
```

`run` and `calibrate` take only a [full model ID](https://platform.claude.com/docs/en/about-claude/models/overview).
A name such as `opus` is refused, because it can move to another model between two arms.

`run` resumes: it skips runs already graded without error and stops after the first usage-limit
exclusion, so the same command continues after a reset. It exits 2 when an arm has no plugin copy to
seed from, the session is worktree-isolated, `claude`, `git` or (with a Codex reader) `codex` is not
on `PATH`, `--root`, `--tmpdir`, `--out`, a `--copy` or a `PATH` entry is not where the rule above
puts it, a plugin the harness finds on disk registers a `WorktreeCreate` hook or has hooks it cannot
read and no `--allow-worktree-hook` accepts it (below), or a login is not a subscription login (below) or a run left git data that git outside the
sandbox would load (below), 3 on the resource guard, 4 on a usage limit, 5 when a case and arm's
seed hash differs between runs, 6 while infrastructure exclusions remain (re-run the same command),
and 7 when runs are at the re-run cap and no other exclusion remains. A run left without a grade is
started again at most `--max-reruns` times (default 3). Each start is written to `starts.jsonl`
first, so a crash or an interrupt counts; a usage limit does not, because it stops the batch. `run`
prints how many runs are at the cap, and `report` fails on each one excluded and on each started run
that wrote no row, so keep `starts.jsonl` beside `graded.jsonl`.

Each child call is stopped, with what it started, after `--timeout-seconds` (default 900): SIGTERM
first, then SIGKILL. SIGTERM, SIGHUP or Ctrl-C to the harness stops every running child the same
way; a SIGKILL of the harness does not. Claude Code and Codex start each command in a session of its
own
([Codex](https://github.com/openai/codex/blob/5158940af5b2ca4289ee7b273f1b3daeb320aa8f/codex-rs/core/src/spawn.rs#L113-L127)),
which a process group signal misses. Codex ends a command on SIGTERM only through a turn interrupt
([handler](https://github.com/openai/codex/blob/5158940af5b2ca4289ee7b273f1b3daeb320aa8f/codex-rs/exec/src/lib.rs#L1420-L1436),
[command
stop](https://github.com/openai/codex/blob/5158940af5b2ca4289ee7b273f1b3daeb320aa8f/codex-rs/core/src/exec.rs#L1017-L1047))
that the SIGKILL after the grace period can cut short. So every call carries a `RESUME_EVAL_CALL`
mark in its environment, and on Linux, once the call ends or times out or the batch stops, the harness kills
every process that still holds it (it reads `/proc`; elsewhere only the process group is stopped). The mark is the
child's to keep: a command that leaves its session and clears or rewrites its environment, or that
forks faster than the five scans 50 ms apart, outlives the call and can change the repository after
the checks between calls. The stop sends its
SIGKILL before it reaps the call's own process, so the signal cannot reach a new group that took the
same id, except where Python lacks `os.waitid` (macOS before Python 3.13), and except for two later
SIGKILLs: the one every call sends its group after it has ended, and one sent while a batch stops
whose call another thread already reaped. Each reaches another group only if every process of the
call's group is gone and the id was reused in between. A call stopped at
the limit is an infrastructure exclusion unless its last turn had already printed a result (for
Codex, completed with no turn started after it, and graded only on what it printed up to that
turn's end, though its kept reader events hold the whole stream; a CLI's own exit 124 is no such
stop), as is a
run that ends without a result, with a failed Codex turn or with an error result other than the turn
cap. So is a Claude run that ended because the API was out of reach: `api_error_status` 401, 403 or
5xx, or no status because the connection failed or there is no login; a 429 is a usage limit, which
stops the batch and gives the run its start back. A run that a refusal stops part way is kept as
unfinished and runs again. Any other API error, such as 400, is the arm's own and scores 0. A Claude
reader's two turns run under `reader.max_turns` and `reader.followup.max_turns`; a turn stopped at
its cap is a non-delivery. `codex exec` has no turn cap, so only the time limit bounds it.

Children receive none of the credential variables in `CREDENTIAL_ENV` (`resume_eval.py`) or
`CLAUDE_CODE_OAUTH_TOKEN`, so they use the saved Claude and Codex logins, and their
`ANTHROPIC_CONFIG_DIR` is the empty `<eval-root>/profiles`: an Anthropic profile in the default
configuration directory would take requests once the subscription login lapses
([precedence](https://code.claude.com/docs/en/authentication#authentication-precedence)). `run` and
`calibrate` refuse to start, and stop the batch before any later `claude` or `codex` call, unless
those are subscription logins, checked in that call's own folder and environment. `claude auth
status` must report `authMethod` `claude.ai` ([CLI
reference](https://code.claude.com/docs/en/cli-reference#cli-commands)). Claude Code 2.1.348 reports
an API key from the environment or a settings file's `env` as `api_key`, `apiKeyHelper` as
`api_key_helper`, a bearer token, a subscription token or an Anthropic profile as `oauth_token`, and
a cloud provider as `third_party`; the test fixtures hold that output with the account values
replaced. `codex login status` must print only `Logged in using ChatGPT`
([`run_login_status`](https://github.com/openai/codex/blob/5158940af5b2ca4289ee7b273f1b3daeb320aa8f/codex-rs/cli/src/login.rs#L565-L630));
the harness passes it `cli_auth_credentials_store=file`, the store `codex exec --ignore-user-config`
reads. A status that cannot be read refuses too, and so does a batch started with
`CLAUDE_CODE_REMOTE` set, where the repository's SessionStart hook would install and run programs
from files a run can write. The harness calls `claude`, `codex` and `git` by the absolute paths
found on its own `PATH` at the start (the base snapshot's `git archive | tar` pipeline finds them on
that same checked `PATH`). Each run's `--settings`, `--mcp-config` and stub `gh` live under
`<eval-root>/stubs`, and the judge runs in `<eval-root>/judge`, outside what a run's sandbox can
write. Claude Code's file tools run outside that sandbox
([sandboxing](https://code.claude.com/docs/en/sandboxing)), so each run's settings deny them edits
to `stubs`, `judge`, `profiles`, `base`, every plugin copy, and the git configuration, `.claude`
folder and `.mcp.json` of every run's repositories, which a later call or git command would load;
sandboxed commands may not write the bare origin's configuration or hooks, or the repository's
`.claude` folder, whose hook scripts its project settings run, either, so a subagent's project or
local memory is not kept. A run's sandbox writes its repository, the bare origin, `worktrees`,
`gh-config`, `gh-calls.log` and `--tmpdir`, never the run folder itself, so it cannot rename its
repository away from that rule. Every git call also gets `core.hooksPath` and `core.fsmonitor`
turned off, and the harness reads and keeps a run's output only from regular files that are not
links and resolve inside the run's folder, and writes no kept copy through a link. Claude Code runs
git outside the sandbox, and the sandbox leaves most of `.git` writable ([git
data](https://code.claude.com/docs/en/sandbox-reference#git-data)), so
every run's git gets `GIT_CEILING_DIRECTORIES` set to the run folder, and before each `claude` or
`codex` call the batch stops with exit 2 if the repository's `.git` is not a folder holding a valid
`HEAD`, `objects` and `refs`, holds `commondir`, `modules` or `objects/info/alternates`, has a
`.git` beside the repository, or the worktree holds a nested `.git` or a `.gitmodules`. Re-running
the same command starts that run again, and the start counts toward `--max-reruns`. The same check
runs before each git command the harness itself runs in a run's repository, such as when it sets up
a reader's copy, and every `claude` or `codex` call must run inside the run's `repo`. These checks
run between calls; git that Claude Code runs outside the sandbox during a call sees what the call
has written so far, so the readers get no `EnterWorktree` or `ExitWorktree`, and a failing
`WorktreeCreate` hook fails any worktree Claude Code would create, a subagent's included. That hook
stops Claude Code's own git; a `WorktreeCreate` hook from a loaded plugin still runs beside it, and
command hooks run [outside the sandbox](https://code.claude.com/docs/en/sandboxing). So before any
run starts, `run` reads the hooks of the plugins it can find on disk:

- each plugin that the managed settings file or its drop-ins under `/etc/claude-code` (or the macOS
  `/Library/Application Support/ClaudeCode`) set true, whatever the other scopes say (a managed
  `false` removes nothing, since Claude Code may apply another managed source instead, and a
  drop-in whose name starts with `.` is skipped, as Claude Code
  [skips hidden drop-ins](https://code.claude.com/docs/en/managed-settings#split-a-file-based-policy-across-teams));
- each plugin that the run's `--settings` (the base snapshot's `enabledPlugins`) or, under it, the
  user's settings set true;
- each plugin installed at user scope that none of them sets, unless its marketplace entry sets
  `defaultEnabled` false or, with the entry silent, every install's manifest does;
- each `--copy`, as `<name>@inline`, which must hold a `.claude-plugin/plugin.json` (without one,
  Claude Code loads the folder as a folder of plugins), and each plugin folder under the user's or
  the repository's `.claude/skills`, as `<name>@skills-dir`.

It reads `hooks/hooks.json`, the manifest's `hooks` and the marketplace entry's `hooks`, from the
install records' paths or, with none, the marketplace entry's source. A plugin that registers
`WorktreeCreate`, whose hooks file lists a mod in `modules` (a mod runs code the harness does not
read, so `themes`, for one, needs the flag below), or whose hooks cannot be read (the refusal says why; this includes a `hooks` value
that is neither a path nor a map, a declared hooks file that is missing, and a hooks file,
`hooks/hooks.json` included, that resolves outside the plugin's folder, even through a link to a
file not yet written), refuses the batch with exit
2, unless `--allow-worktree-hook <name@marketplace>` names it. This repository's own settings enable
`source-control`, whose hook places the worktree, so a batch here passes
`--allow-worktree-hook source-control@melodic-software`. session-flow lists its own mod, so a
`--copy` of it whose `hooks/hooks.json` lists `modules` also needs
`--allow-worktree-hook session-flow@inline`; leave that flag out for a copy from before the mod.
Naming a plugin the batch does not load, or one with neither a hook nor a mod, is an error. Any
loaded marketplace plugin whose install folder or marketplace folder (links resolved) is under
`/tmp`, `--tmpdir` or `--root`, a user skills plugin whose folder resolves there, and a Claude
configuration folder there or whose `settings.json`, `skills`, `agents`, `commands`, `plugins`
or install and marketplace records link there, or with any file, folder or link at any depth of
its `skills`, `agents` or `commands` folders that resolves there (a walk that follows folder
links resolving elsewhere, walks each real folder once, and also refuses
on a folder it cannot list or past 10,000 entries, naming the top-level entry that holds the
most), refuse the batch with exit 2 whatever
`--allow-worktree-hook` says, since a run's sandbox could rewrite there what a hook, mod or MCP
server runs outside it, or the settings, install records, and the skills, agents and commands
whose frontmatter can hold command hooks;
the plugins are read once the base snapshot is built, since its project settings enable some, and
again before each later `claude` call. `CLAUDE_CODE_PLUGIN_DIRS`, `CLAUDE_CODE_PLUGIN_CACHE_DIR` or
`CLAUDE_CODE_PLUGIN_SEED_DIR` in the environment, even set empty, refuses the batch before anything
is built and is never passed to a run, since
a run would load plugins from folders the harness does not read; a settings `env` block that sets
one is not checked, and whether Claude Code applies it before loading plugins is unverified. Before each
later `claude` call the harness reads the same plugins again and stops the batch with exit 2 if they
differ from what it checked: a plugin added or removed, a hook command added, removed or changed,
or, for a plugin with a `WorktreeCreate` hook, a mod or hooks it could not read, a changed pin. A pin is
each folder the plugin loads from, with links resolved, and its install record's version and
commit (else the marketplace entry's version and the marketplace's last update and catalog sha256)
and its manifest's version, so an update that keeps the hook's command but runs a new script stops
the batch. For a plugin whose hooks it could not read, which leaves no hook command to compare, the
pin also holds the sha256 of its manifest, its `hooks/hooks.json` and each hooks file its manifest
or marketplace entry declares, and its marketplace's catalog sha256 and last update, installed or
not, so an edit to its entry's inline hooks is caught too. A plugin with no install record for
which no folder is found, including one whose catalog it could not read, is pinned by that
catalog's sha256 and last update; a marketplace record that is not an object pins both as null,
except an empty or false-like one, which counts as no record. A plugin for which no folder is
found and whose marketplace has no record, or whose install records themselves cannot be read,
is not pinned, so nothing about it but its read error is compared; its accepted row shows `"pins": []`.
`run` records each
accepted plugin, its hook commands and its pins once in `<out-dir>/worktree-hooks-accepted.jsonl`,
and `report` prints an `accepted risk:` line for each; that file holds local paths and hook
command strings, so share it as you would the machine's plugin list.
The guard cannot see plugins synced from a claude.ai account, plugins that server-managed settings
or OS policy (macOS managed preferences, the Windows registry) enable, or plugins that a
`.claude/settings.local.json` the repository tracks enables, even one the user's settings disable,
since it does not read them; check `/plugin` for them before a batch. A change to the installed
plugins or settings outside the run's repository that a call makes is caught only before the next
call (each run's settings already deny writes to the repository's `.claude` folder), and with
`--jobs` above 1 (the default is 4), calls in other jobs that already passed their check may run with a plugin one job
changed. The harness does not refuse
[`CLAUDE_CODE_ENABLE_BACKGROUND_PLUGIN_REFRESH`](https://code.claude.com/docs/en/env-vars), which
reloads plugin state at a turn boundary after a background install, or `CLAUDE_CODE_PLUGIN_DIR_WATCH`,
which reloads a mod when its code changes (by default for skills-folder mods in a session of more
than one prompt); either can change what a call loads after its check. Pins cover only
the files inside a plugin's folder and, apart from the hashes above, identify them by the folder,
versions and commit, not by content, so these are not caught: an edit to a hook script in place
that changes none of them, such as an installed plugin's cached files edited in place, or a
marketplace-source, `--copy` or skills-folder plugin edited without a version bump; for a plugin
whose hooks it could not read, an edit to a manifest or hooks file that resolves outside its folder,
through a link or a `../` path, which is hashed as null, or a hooks file its marketplace entry
declares when its marketplace record or catalog cannot be read, or one its manifest declares when
the manifest cannot be parsed; an edit in place to a mod's module file, since only its listing in
`modules` is compared; a plugin folder reached through a link that sits under `/tmp`, `--tmpdir`
or `--root` but points outside them, which passes the folder check since only the link's target
is compared, though a run can re-point the link during a call, and the same for a configuration
folder reached that way; a skills plugin in the base snapshot's project skills folder, which is
under `--root` and is not checked (runs load their own repository's `.claude`, which their
settings deny writes to); a `CLAUDE_CONFIG_DIR`, `installPath` or `installLocation` that is
relative or starts with `~`, which the harness resolves against its own working folder while each
run resolves it against its own, so the check can guard the wrong folder, and an empty
`CLAUDE_CONFIG_DIR`, which the harness reads as `~/.claude`; a plugin whose install records parse
but are malformed, which is pinned by nothing, so with `--allow-worktree-hook` its install folder
is not checked for being under `/tmp`, `--tmpdir` or `--root`; for a plugin whose install
records cannot be read, any edit; on Python 3.10 to 3.12, a hooks path in a link loop stops `run`
with a traceback, not a refusal, before the next call, a hooks path holding a NUL byte refuses
the batch whatever `--allow-worktree-hook` says, and a catalog or hooks file that is a pipe hangs
it; a change to a
program on `PATH` or a file outside the folder that a hook command runs; and a change to settings a
hook reads, such as its plugin configuration. Any other hook, from a plugin, the user's settings or
the repository's project settings, that runs git in the run's repository during a call sees what
the call has written. Managed settings that set `disableAllHooks` or `allowManagedHooksOnly` also drop
the harness's hook. When either product changes which variables select a credential, update the list
from Claude Code's
[precedence](https://code.claude.com/docs/en/authentication#authentication-precedence),
[variables](https://code.claude.com/docs/en/env-vars) and
[federation](https://platform.claude.com/docs/en/manage-claude/wif-reference) pages and Codex's
[variables](https://learn.chatgpt.com/docs/config-file/environment-variables) page. Compare only
groups run under the same limits and exclusion rules.

`report` writes one `<arm>.<reader>.json` per group in plugin eval's schema; with more than one
`--graded`, groups are suffixed `@<n>` by file position, which makes an A/A pair. With
`--baseline`, each group of the same reader also gets
`pairs/<group>--vs--<baseline>/{<group>,<baseline>}.json`, scored only on the probes both arms
grade. Accuracy and the result files hold delivered runs only; a run that did not deliver
(a denial, no handoff, zero turns, a result error) is counted as a per-case non-delivery rate
instead. Each run's `--settings` file gives auto mode one environment entry naming the run's
repositories and their local bare origin. The entry adds no allow rule: it gives the classifier
the context to allow git against that origin instead of denying it as an outside remote.
Deletes, force-pushes, resets and history rewrites stay outside it. A reader whose denials, in
its main turn or its follow-up, were all refusals by a plugin's PreToolUse hook (a writer
refused this way stays a plain denial; the
guardrails hooks stay loaded, as the owner runs them) is `hook-blocked`, named by the hook's
plugin, event and refusal line: it scores no accuracy and is counted apart from the
non-delivery rate. Each group line and each pair's `hooks` line print the hook-blocked runs
and the runs in which a hook refused any call, delivered or not; the `hooks` line also prints
the paired hook-blocked rate change. Compare a pair's accuracy with `/evals:plugin-eval`'s
`scripts/noise-report.py <group>.json --baseline <baseline>.json --margin <M>`. Each pair
line prints `h`, the 95% interval's half-width; on an A/A pair of `before` runs, M = 1.43h
for accuracy, `--nondelivery-margin` = 1.43h for the non-delivery rate and `--hook-margin` = 1.43h
for the hook-blocked rate, each rounded up to 0.01. When neither A/A half has a run of that
kind, h is 0 and its margin 0.01, so one such run in the compared pair fails it: read a
`non-delivery rise:` or `hook-blocked rise:` against the run counts on its pair lines before
calling it real.
`--token-margin` is a fraction of baseline the whole-run reader m1 interval may reach.
`report` exits 1 on any `left out`, `case drop:`, `pass-to-fail:` (only with `--threshold`),
`non-delivery rise:` (only with `--nondelivery-margin`), `hook-blocked rise:` (only with
`--hook-margin`), `token rise:` (only with `--token-margin`),
`untagged:` or `seed mismatch:` line, and 2 on an unknown `--baseline`.
