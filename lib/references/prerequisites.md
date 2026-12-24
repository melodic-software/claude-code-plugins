# Prerequisites Convention

A plugin declares every external dependency it needs in one file, `prerequisites.json` at the
plugin root. One checker reads that file for setup skills, check skills, hooks and the fleet
report, and one CI gate fails when the file and the plugin's scripts disagree. The absence
classes, and the rule that a skipped feature is never silent, stay in
[`docs/plugin-philosophy.md`](../../docs/plugin-philosophy.md#prerequisites-and-failure-behavior); this
document owns the file, the checker, the gate, and the rule for
[offering a fix when a check fails](#when-a-check-fails-offer-the-fix-run-it-on-a-yes).

## What the file declares, and what it does not

Declare a tool, runtime, system library, package, environment variable or foreign MCP server
that the plugin's files run or read. A plugin with no such dependency ships no file. git, bash,
sh and the POSIX utilities are assumed and never declared.

Three needs have a native mechanism instead, so the file never declares them:

| Need | Declare it in | Rule |
| --- | --- | --- |
| Another plugin that must be enabled | `dependencies` in `plugin.json` | The native field owns it. An optional collaborator stays presence-gated in prose. |
| A secret a hook or MCP server reads | a `userConfig` option with `sensitive: true` | The native option owns it; a secret never goes in this file. |
| Node packages at the plugin root | `package.json` and a lockfile | The native install owns them. Packages it cannot install follow the [on-demand dependencies convention](../../docs/contracts/on-demand-dependencies/README.md); declare those as `node-pkg`. |

- **Pointer**: when checking what Claude Code does with a declared plugin dependency or a
  sensitive option, fetch
  [plugins manifest reference § dependencies](https://code.claude.com/docs/en/plugins/manifest-reference#dependencies)
  and [§ User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
  live.

The `env` kind is for a variable a command run through the Bash tool reads, such as a CLI's API
key. `userConfig` values do not reach that environment.

As of 2026-10-07 the [plugin manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference)
has no field for external binaries, runtimes, environment variables or system libraries, and
the Bash tool's environment carries no plugin variables. Recheck when that page adds such a
field; a native field replaces this file.

## The file

[`prerequisites.schema.json`](../../schemas/prerequisites/prerequisites.schema.json) is the schema. A file has one required
key, `requires`, a list of entries, and one optional key, `session_probe`, which opts the plugin
into the session-start probe ([the checker](#the-checker)). There is no version key: a change to the format migrates every
file and every reader in the same change, and this document changes with it.

```json
{
  "requires": [
    {
      "id": "gh",
      "kind": "cli",
      "need": "required",
      "for": ["skill:work", "hook:claim-guard.sh"],
      "detect": {
        "any": ["gh"],
        "version": { "args": ["--version"], "pattern": "gh version ([0-9.]+)", "min": "2.94.0" }
      },
      "degrade": "Without gh, /work-items:work stops before it claims an item.",
      "install": { "docs": "https://cli.github.com/", "brew": "gh", "winget": "GitHub.cli", "apt": "gh" },
      "check": "/harness-ops:prerequisites"
    }
  ]
}
```

Every entry carries the first seven fields; `check`, `platforms` and `when` are optional:

| Field | Meaning |
| --- | --- |
| `id` | Unique in the file, lowercase. The row key in every report and the name the gate matches. |
| `kind` | `cli`, `runtime`, `system-lib`, `python-pkg`, `node-pkg`, `env` or `mcp`. It sets the shape of `detect`. |
| `need` | `required` or `optional`, relative to the scopes in `for`. |
| `for` | Who needs it: `plugin`, `skill:<name>`, `hook:<script>` or `mcp:<server>`. A `hook:` script is a Claude Code hook script or a git-hook entry script (`hook:lint.sh`); the session-start probe reports a missing entry for either. |
| `detect` | How the checker finds it. The shape depends on `kind` (next table). |
| `degrade` | What stops working without it, and what still works. The checker prints it. |
| `install` | Hints keyed by package manager or `docs`. The checker prints them and never runs them. Key order is not a preference. |
| `check` | Optional. A skill a person runs to re-check, such as `/harness-ops:prerequisites`. `check` mode and `report` print it; hook notices never do ([Hook notices](#hook-notices)). |
| `platforms` | Optional. Non-empty list of unique Node `process.platform` values (`linux`, `darwin`, `win32`) where this probe runs. On any other platform, an optional entry reports `unverified` with its `degrade` text instead of running the probe; a `required` entry never downgrades to `unverified`. |
| `when` | Optional. `{ "config_any": [...] }`: the entry is needed only where one of these configs is found. An item is a config, or `{ "file": <config>, "pattern" }` where the file's text must also match the regular expression. A config is either a file name, found in the project directory (`CLAUDE_PROJECT_DIR`, else the working directory), a directory above it, or anywhere git tracks it in that directory's repository; or a path from the repository root, matched against tracked files, where `*` and `?` match within a segment and a whole `**` segment matches any depth, the root included (`**/.github/workflows/*.yml`). No segment is `.` or `..`, a path never starts with `/`, and a bare name has no wildcard. Where none is found, `probe` stays silent about the entry and `check` reports it `INFO`. Tracked files come from one `git ls-files` per run, only when no name is found by the upward walk and the project directory is inside a repository; when git is missing, fails or runs past two seconds, the entry counts as needed. Untracked files below the project directory do not count. A hook plugin sets `when` on a tool only one of its adapters runs, so a repository that never adopted that tool hears nothing about it. |

`need` and `for` together give the absence class. `required` for `plugin` means the plugin cannot
work without it; hook plugins use that for `node`. `required` for `skill:x` means skill `x` stops
at its entry point. `optional` means the scope continues with a reduced result and says so.

| `kind` | `detect` | Resolves when |
| --- | --- | --- |
| `cli`, `runtime` | `any` (names, first match wins), optional `local_bin` (paths tried upward from the working directory, up to eight levels), optional `version` (`args`, a `pattern` whose first group is the version, `min`, optional exclusive ceiling `below`, optional `latest` release source), optional `reject_store_alias` (`true` skips Windows `WindowsApps` directories, so a Microsoft Store App Execution Alias never counts) | A name is on `PATH` or a `local_bin` path is executable, and the version is at least `min` and, when `below` is set, under it. A runtime lists its ladder in `any`, such as `["python3", "python", "py"]`. On Windows a Store App Execution Alias counts as found, except the Python install stub, unless the entry sets `reject_store_alias`. |
| `system-lib` | `probe`: `args` (the first item is the binary; `${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, and `${user_config.<key>}` expand at probe time), optional `any` (candidate binary names tried on `PATH` in order), and `pattern` | The probe output matches the pattern, for example `ffmpeg -encoders` listing `libx264`. |
| `python-pkg` | `any` (interpreters) and `import` (a module name) | The first interpreter found imports the module on its own, or, when the plugin commits `requirements.txt`, any listed interpreter on PATH imports it from the set its install hook put in the plugin data directory for that interpreter ([on-demand dependencies, Rule P3](../../docs/contracts/on-demand-dependencies/README.md#rule-p3-install-into-the-plugin-data-directory-keyed-by-lock-and-interpreter-spec)), imported the way the plugin's launcher runs it. When only that set could hold the module and the data directory is unknown (no `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified`. |
| `node-pkg` | `module` and `paths` (relative to the plugin root, or starting with `${CLAUDE_PLUGIN_ROOT}` or `${CLAUDE_PLUGIN_DATA}`) | `<path>/<module>/package.json` exists under one of the paths. |
| `env` | `name`, optional `launcher_supplied` (boolean) | The variable is set and not empty. The value is never printed. When `launcher_supplied` is `true` and the variable is unset, an optional entry reports `unverified` noting a launcher may supply it; a `required` entry still reports `missing`. |
| `mcp` | `server` | Only the agent can tell, from its tool list. The checker reports `agent-check` and never fails on it. |

A version floor compares dotted numbers numerically, so `2.10` is newer than `2.9`. When the
version cannot be read, the entry reports `unverified` and does not fail.

A `version` may also carry `below`, an exclusive ceiling in the same dotted-number format. A
detected version at or above `below` reports `outdated`, with a detail naming the supported range
(`>= <min>, < <below>`). `below` must be greater than `min`; a manifest that sets it at or under
`min` fails the schema. An entry without `below` has no ceiling.

A `version` may also carry `latest`, where the CLI's newest release is read: `npm:<package>` or
`github:<owner>/<repo>`. Only the `latest` mode reads it, through the shared once-a-day version check
(`lib/cli-version-check.mjs`, a generated copy beside the checker in each plugin that sets it). That
mode reports only, at most once a day per machine per entry, and never installs. `check` and `report`
ignore it.

## The checker

`lib/prerequisites.mjs` is the one reader; `lib/prerequisites-manifest.mjs` beside it loads and
validates the file. The checker uses the Node standard library only, never installs anything, and
never prints an environment value. Each plugin with a valid file carries generated copies in its own
`lib/`, because an installed plugin cannot see the repository root. `scripts/shared-copies.txt`
lists the copies of the checker, `scripts/shared-copy-parts.txt` lists the modules that go with each
copy, and `scripts/sync-shared-copies.sh` regenerates both.

| Mode | Use | Output |
| --- | --- | --- |
| `check <plugin-root> [--for <scope>] [--data-dir <dir>]` | Setup and check skills, and a skill's own entry point | One `PASS`, `FAIL`, `WARN` or `INFO` line per entry, with the `degrade`, `install` and `check` text on a failure, then a summary line. `--for` keeps that scope's entries plus the `plugin` ones. |
| `latest <plugin-root> [--for <scope>] [--data-dir <dir>]` | A skill's load-time line, for entries whose `version` sets `latest` | One line per in-scope entry that is behind its latest release, missing, or could not be compared, at most once a day per machine; nothing otherwise. Always exits 0 except on a usage error, a file that fails the schema, or an unknown data directory (2). A skill shows its consumer's update hint beside the line from its own configuration; the line carries none. |
| `report --plugin-root <dir>...` | The fleet table | A TSV table (`plugin id kind need status check install`) and `missing=N present=M`. |
| `probe <plugin-root> [--run-if-unset-or-true <OPTION>]` | The plugin-diagnostics SessionStart runner, for each plugin that declares `session_probe` | A notice on both hook channels for each missing entry a `hook:` scope needs, once per session. `--run-if-unset-or-true` closes the probe when `CLAUDE_PLUGIN_OPTION_<OPTION>` is set to anything but `true`. |

Exit codes: 0 when every required entry resolves, 1 when a required entry is missing or below its
floor, 2 on a usage error or a file that fails the schema. `probe` exits 0 after a notice, the
exit code for a hook that prints JSON
([hooks, exit code 0](https://code.claude.com/docs/en/hooks#exit-code-0), as of 2026-10-11;
recheck when that section changes the exit code it names for JSON output); it still exits 2 on a
bad file.

A hook plugin registers no SessionStart row for its prerequisites. It declares `session_probe` at
the top of its `prerequisites.json`, naming its kill-switch option, if it has one:

```json
"session_probe": { "run_if_unset_or_true": "EXAMPLE_ENABLED" },
```

plugin-diagnostics' one SessionStart row, `hooks/prerequisites-fleet.mjs`, runs the `probe` of each enabled
plugin that declares it, as a child with that plugin's `CLAUDE_PLUGIN_ROOT` and
`CLAUDE_PLUGIN_DATA`, and prints their notices as one message. It skips a plugin whose
`run_if_unset_or_true` option (`EXAMPLE_ENABLED` reads `example_enabled`) is set to
anything but `true` in the operator's settings, else in the option's declared default. A plugin
that does not declare `session_probe` is never probed at session start.

A skill runs the checker with the plugin's paths substituted inline, because the Bash tool's
environment has no plugin variables:

```bash
node "${CLAUDE_PLUGIN_ROOT}/lib/prerequisites.mjs" check "${CLAUDE_PLUGIN_ROOT}" --for skill:<name> --data-dir "${CLAUDE_PLUGIN_DATA}"
```

Only dependencies a hook needs notify at session start. A dependency only a skill needs reports
when that skill runs, so a person who never runs the skill is never asked to install its tools.
`probe` keeps its once-per-session latch in `${CLAUDE_PLUGIN_DATA}/skip-notices/`, under the same
marker name `hook::notice_once` uses for its `prerequisite` class.

### When node is absent

The checker needs `node`, so each copy ships two stubs beside it. `lib/prerequisites.sh` (POSIX
sh) and `lib/prerequisites.ps1` (Windows PowerShell or pwsh) run the checker with the same
arguments and exit code when `node` is on `PATH`. Without `node` they print this one line and exit
1:

```text
prerequisites: node was not found on PATH, so no prerequisite was checked. Install Node.js from https://nodejs.org/en/download, then run this check again.
```

## Hook notices

Two notices cover a hook's dependencies. A missing hook dependency's notice ends with a command
that runs the plugin's own checker in `check` mode, the plugin root already resolved, because the
Bash tool's environment has no plugin variables: `diagnose with: node "<root>/lib/prerequisites.mjs"
check "<root>"`, where `<root>` is the absolute plugin root. `check` mode is the per-plugin entry point and prints each failure's `degrade` and `install` text;
`report` prints the fleet table. The command passes no `--data-dir`, so a hook's `python-pkg` or
`node-pkg` entry that only the plugin data directory holds reports `unverified` there.

The node notice names the plugin that printed it, plugin-diagnostics (the `name` in the
`.claude-plugin/plugin.json` beside the stub's `lib/`), and `/harness-ops:prerequisites`, passed by its
row and gated on harness-ops being enabled, because the notice
speaks for the whole fleet. A plugin has no separate prerequisites skill: its bundled checker is the
read-only entry point the model runs. A probe the checker
cannot express stays a script in that plugin's `scripts/`: `check-hook-registration.sh` for hook
registration, `check-mod-load.sh` for whether a mod can load. The plugin's `degrade` text and README
name it, and it runs after the checker. Neither notice names `/<plugin>:setup`,
because `setup` is manual-only (the
[philosophy](../../docs/plugin-philosophy.md#setup-is-explicit-and-repeatable) explains the split). No hook installs anything except the
`SessionStart` install hook of
[on-demand dependencies Rule P2](../../docs/contracts/on-demand-dependencies/README.md#rule-p2-install-from-a-hook-never-while-a-skill-runs-spec).

| Notice | Fires | How |
| --- | --- | --- |
| `node` is missing | `SessionStart` except on compaction, once per session | plugin-diagnostics carries the fleet's one shell-form `SessionStart` row that runs `lib/prerequisites.sh node-notice`, then `lib/prerequisites.ps1 node-notice`. Under a POSIX shell the first command runs and `${PPID:+exit}` ends the row; under PowerShell the second command runs. Both stubs share a latch keyed by session id in the temp directory, so a session sees one notice. The stubs still take a kill-switch option as the last argument; plugin-diagnostics' row passes none. |
| Another hook dependency is missing | `SessionStart` except on compaction, for an entry whose `for` names a hook, via plugin-diagnostics' runner of each `session_probe` plugin's `probe`; and at the point of use | `hook::require <id>` in `lib/hook-output.sh`. It fails open: when `<id>` is not on `PATH` it prints one skip notice per session and agent and exits 0. The text comes from the plugin's declared entry, `degrade` and the install map, and ends with the checker command. An entry that names only a skill never notifies at session start. |

- **Pointer**: when checking which shell runs the node-notice row on each platform, fetch the
  `shell` field in [hooks § Command hook fields](https://code.claude.com/docs/en/hooks#command-hook-fields)
  live; when checking which shells set `PPID`, fetch
  [POSIX Shell Command Language § 2.5.3 Shell Variables](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html#tag_19_05_03)
  live.

Both session-start notices need plugin-diagnostics enabled (it is on by default). Without it, no notice says `node` is missing,
and a missing hook dependency is reported only at the point of use, by `hook::require`. The
runner finds enabled plugins from `enabledPlugins` in the user, project and managed settings
files (a managed value wins, and a managed file it cannot parse makes it probe nothing) plus
`installed_plugins.json`, taking the current project's install record by the scope rule of
`claude plugin list`, never by running it, which would start a nested `claude` on every session
start; it reads kill switches from `pluginConfigs` in the user and managed settings files. It does
not see plugins loaded with `--plugin-dir`, options set only through `--settings`, or
server-managed policy.

Both rows run synchronously, because their notices are for the user: an async hook's
`systemMessage` goes to Claude on the next turn and is not shown to the user
([hooks § How async hooks execute](https://code.claude.com/docs/en/hooks#how-async-hooks-execute),
as of 2026-11-02; recheck when that section changes who sees an async hook's `systemMessage`).

The group holding the node-notice row and the group holding the runner row both carry
`"matcher": "startup|resume|clear|fork"`, which leaves out `compact`. Both latches are keyed by
session id, so where a compaction keeps the session id (this repository inferred that from
transcripts and has not probed it from a hook payload), a re-fire there would find them set,
print nothing and only start processes. `clear`, `resume` and `fork` stay: each can begin a context that has not seen the
notice. `scripts/node-notice-rows.test.sh` pins both rows, their matcher, and that no other plugin
carries a prerequisites row.

No `SessionStart` row launches `node` in exec form, because that spawn fails on every new session
when `node` is missing, and the node notice already tells the user. A `SessionStart` row that
needs `node`, the runner row included, runs `lib/node-or-skip.sh` and then `lib/node-or-skip.ps1`
in the node-notice row's polyglot shape, both with the same arguments. With `node` on `PATH` the
stub runs it with those arguments, stdin and exit code; without it, the stub exits 0 and prints
nothing. The same test pins that no `SessionStart` row is exec-form `node`, that each node-or-skip
row is the canonical polyglot, and that each one exits 0 silently without `node` under bash,
dash and PowerShell.

- **Pointer**: when checking the SessionStart sources, or what a compaction does to the session
  id, fetch [hooks § SessionStart](https://code.claude.com/docs/en/hooks#sessionstart) live.

`hook::require` reads an entry with bash alone, from its `id` to the next one, so write `id` first in every entry.

`hook::require_jq_blocking` stays separate. It denies the call, so it prints its reason every time
and does not latch.

### The jq gate: two postures

A hook that cannot parse its payload either lets the call through (fail open) or denies it (fail
closed), and the calling hook chooses by which function it calls
([#2146](https://github.com/melodic-software/claude-code-plugins/issues/2146)):

- `hook::require jq` fails open, after the notice. It is the default, for advisory and cosmetic
  hooks, whose finding is a prompt and is worth less than the call it would stop.
- `hook::require_jq_blocking` fails closed, for a guard that blocks an irreversible operation. A
  guard a missing dependency switches off guards only the machines configured for it.

The fail-closed class is the guards that already fail closed on another unparsable input: each
carries a `MAX_COMMAND_LEN` ceiling above which a command is denied unread.
`plugins/guardrails/hooks/require-jq-posture.test.sh` derives the class from that ceiling, so a
guard joins it by adding the ceiling, never by a list. `block-noncanonical-commit` also exits 2 but
stays fail-open: it guards a reversible message shape and has no ceiling.

The postures are two functions, not one with a flag, because an omitted flag would default to fail
open and silently reintroduce the defect #2146 reports. Two names make the posture greppable and
the fail-closed path impossible to reach by accident.

Without jq, a fail-closed guard cannot read any command, so it denies every Bash and PowerShell
call until jq is installed or the guard's own `*_enabled` option is set to false;
`hook::check_enabled` honors that switch before the gate runs.

## When a check fails: offer the fix, run it on a yes

A notice or a failed `check` tells the person what is missing; it does not leave them to run the
fix. When a prerequisite check fails in an interactive session, the agent offers the fix and runs
it only after the user says yes in this session. Nothing installs without that yes. An unattended
or autonomous run (a loop lane, CI, a background session) has no one to say yes, so it keeps the
report-only behavior: it prints the repair line and stops or degrades per the absence class. A
`check` skill's own check stays read-only; the offer follows its report. A hook notice is not
consent; the user's yes in this session is.

How the agent offers and runs the fix depends on how the fix is delivered and what it writes:

| Fix | Offer and run |
| --- | --- |
| Plugin-owned, hash-pinned install into the plugin data directory: the same command the plugin's `SessionStart` install hook runs ([Rule P2](../../docs/contracts/on-demand-dependencies/README.md#rule-p2-install-from-a-hook-never-while-a-skill-runs-spec)), or the repair line of Rule 3 or P4 | Name the command, then run it directly on a yes. |
| `sudo`, a system-wide package, or a global install | Write the commands to a script file, show its contents, and run it on a yes, reading the result back from a log file. When it needs a password the agent cannot supply, the user runs the script and the agent reads the log. |
| A `setup` skill's `apply install-*` subaction | Ask the user to type `/<plugin>:setup apply install-<name>`. A `setup` skill sets `disable-model-invocation`, so the agent cannot invoke its `apply` ([setup is explicit](../../docs/plugin-philosophy.md#setup-is-explicit-and-repeatable)). |
| A large download, such as a model | State its size and source before asking, then offer it through the row above that matches how it is delivered; a download behind a `setup` subaction is still the user's to type. |
| Nothing the agent can run: a credential, an account, a service, an MCP server's configuration, or an `install` hint that is only a URL | Say what is missing and where to get it, and stop. The user does it; the agent never improvises a command for it. |

A plugin enabled mid-session needs the first row, because its install hook has not run: no
`SessionStart` source in the matcher table cited above is a mid-session enable, and the hooks page
says only that plugin hooks merge when the plugin is enabled
([hooks § SessionStart](https://code.claude.com/docs/en/hooks#sessionstart), as of 2026-10-11;
recheck when the matcher table gains a source or the page describes a mid-session enable). Running the
hook's command on a yes makes a new session unnecessary.

The fix is the declared one: the `install` hints, the repair line, or a `setup` skill's
`apply install-*` subaction. This rule adds no `apply` verb and no subaction
([install subactions](../../docs/plugin-philosophy.md#install-subactions-and-refusal)), and it never runs
an undeclared tool.

## The CI gate

`node scripts/check-declared-prerequisites.mjs` runs in CI and checks three things:

1. Every `plugins/*/prerequisites.json` passes the schema.
2. Every plugin with a valid file carries the three generated checker copies.
3. No plugin file runs a tool from `scripts/prerequisites-tools.txt` that its file does not
   declare. A declaration covers its `id`, every name in `detect.any`, and a `system-lib` probe
   binary.

The scan reads scripts (`.sh`, `.bash`, `.mjs`, `.js`, `.cjs`, `.py`, `.ps1`, `.psm1`) and the
shell blocks and `` !`...` `` lines of each `SKILL.md`. It skips comments, heredoc bodies,
single-quoted text, case labels, and test, fixture and eval files. It finds a tool at a command
position or in a call such as `spawnSync("gh", ...)` or `shutil.which("uv")`. A tool run through a
variable is invisible to it. A line that carries `prereq-ok: <reason>` is exempt.

`scripts/prerequisites-baseline.txt` lists today's gaps, one `<plugin> <gap>` row each. The gap is
a tool name, or `schema` for a file not yet in the schema's shape. The gate fails on a gap the
baseline does not list and on a row with no gap behind it, so the list only shrinks. After
declaring a tool or converting a file, regenerate the list:

```bash
node scripts/check-declared-prerequisites.mjs --write-baseline
```

To watch for a new tool, add its command name to `scripts/prerequisites-tools.txt` and regenerate
the baseline in the same change.

## Named readers

- `schemas/prerequisites/prerequisites.schema.json`, `lib/prerequisites.mjs`, `scripts/check-declared-prerequisites.mjs`, `scripts/prerequisites-tools.txt`
- `plugins/guardrails/hooks/require-jq-posture.test.sh` (asserts `### The jq gate: two postures`)
- `plugins/harness-ops/skills/prerequisites/SKILL.md`, `plugins/{disk-hygiene,guardrails,plugin-diagnostics}/README.md`, and prerequisite-notice eval cases
