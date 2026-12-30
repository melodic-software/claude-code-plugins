# Changelog

All notable changes to the `rate-limits` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [6.0.11] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [6.0.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-stdin.sh`.

## [6.0.9] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/write-snapshot.mjs`.

## [6.0.8] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`.

## [6.0.7] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [6.0.6] - 2026-12-24

### Changed

- Internal cleanup of the hooks module: a repeated snapshot check within five minutes no longer reads the snapshot file. Output is unchanged.

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [6.0.5] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [6.0.4] - 2026-12-23

### Changed

- The reader contract names the floor drift gate by its current name.

## [6.0.3] - 2026-12-23

### Changed

- README: removed the list of retired tests, a repeated process budget and outdated option-setting steps.

## [6.0.2] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Simplified how the snapshot writer checks its preserve key; what it writes and when it skips is unchanged.

## [6.0.1] - 2026-12-23

### Changed

- `/rate-limits:setup check` reads only the staleness line of the reader contract.

## [6.0.0] - 2026-12-23

### Removed

- **Breaking:** `/rate-limits:setup` no longer looks for or moves the `~/.claude/rate-limit-guard/` directory the plugin used before its rename to `rate-limits`. `check` drops its row for that directory, and `apply`, which did nothing else, is gone. The module and the stop hook already ignored the old directory. If you still have it, move it by hand: end any session still running the plugin under its old name; if your `statusLine` command names a path under `~/.claude/rate-limit-guard/`, remove or change that command; to keep the old stop records, put the lines of `~/.claude/rate-limit-guard/stop-events.jsonl` before those in `~/.claude/rate-limits/stop-events.jsonl`, or move the file there if there is none yet; then delete `~/.claude/rate-limit-guard/`.

## [5.0.17] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [5.0.16] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [5.0.15] - 2026-12-21

### Changed

- Synced shared helpers (`write-snapshot.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [5.0.14] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [5.0.13] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [5.0.12] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The shared stdin reader reports a stdin that stays open and sends no byte for the whole read timeout as a timeout, with a "BLOCKED:" line on stderr, instead of an empty payload. This plugin's hooks still skip the call on any failed read, so apart from that line they behave as before. A stdin that closes with no bytes is still read as empty ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).

## [5.0.11] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [5.0.10] - 2026-12-14

### Changed

- The reader contract's operable floor states the account-switch read as "a consumer reads `.oauthAccount.emailAddress` directly" without the `MUST` booster; the reason already follows in the same bullet, and the requirement is unchanged.

## [5.0.9] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [5.0.8] - 2026-12-08

### Changed

- The reader contract's `.oauthAccount.emailAddress` observation is rechecked against Claude Code 2.1.339.

## [5.0.7] - 2026-12-08

### Fixed

- The setup skill and reader contract no longer give a wrong count of the plugin's userConfig options; setup now points at the check step's option table instead.

## [5.0.6] - 2026-12-04

### Changed

- Sync `hooks/hook-stdin.sh` to restore `readonly HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10` after removing `lib/hook-utils.sh` coexistence (#20855).

## [5.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-stdin.sh`, and `hook-telemetry.sh` shared modules in `hooks/record-rate-limit-stop.sh` (#20855). No runtime behavior change.

## [5.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [5.0.3] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [5.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [5.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [5.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [4.2.11] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [4.2.10] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [4.2.9] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [4.2.8] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [4.2.7] - 2026-11-28

### Changed

- Trimmed `/rate-limits:setup` user-invoked frontmatter description (699 -> 144 chars) to a one-line summary without trigger phrasing.

## [4.2.6] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [4.2.5] - 2026-11-26

### Changed

- `/rate-limits:setup` points at the hooks reference for what a hook that cannot start does, and at the plugin CLI reference for what an uninstall deletes, instead of stating them ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [4.2.4] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [4.2.3] - 2026-11-23

### Changed

- `scripts/check-mod-load.sh` now runs the shared mods-floor check (`lib/mod-load-check.sh`, generated from the repository's `lib/`); its rows, wording and exit codes are unchanged.

## [4.2.2] - 2026-11-21

### Changed

- `plugin.json` declares the mods floor as `engines["claude-code"]`, `">=2.1.287"`. Claude Code 2.1.323 and later read it and do not install, update or load the plugin outside that range; 2.1.76 through 2.1.322 ignore it, and 2.0.15 through 2.1.75 refuse to load a manifest that has it. `scripts/check-mod-load.sh` still checks the floor from `prerequisites.json`, because the builds below the floor do not read the field.

## [4.2.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [4.2.0] - 2026-11-19

### Added

- `account_switch_url` names the link the options line gives for switching accounts. Unset, the line says the user can switch accounts with no link; the plugin no longer ships a link to one organization's account-rotation repository. A value that is not one http(s) URL reads as unset, with one transcript line naming it.

### Changed

- The reader contract's drain-then-pause bullet names the `account_switch_url` option in place of that link.

## [4.1.3] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [4.1.2] - 2026-11-19

### Changed

- The README no longer restates when Claude Code reloads a module after its options change; it points at the `Register` doc comment instead.

## [4.1.1] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [4.1.0] - 2026-11-18

### Added

- draw a window change as a compact row with buttons in Desktop

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [4.0.9] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [4.0.8] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [4.0.7] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [4.0.6] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [4.0.5] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- The `status` tool description now lists every notice the model_notices option adds, including restated windows after a compaction, resume or /clear and the line sent when a window's reset time moves earlier.
- The reader contract and setup skill read in plain case and state the account-switch guard's three sides directly.

## [4.0.4] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [4.0.3] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [4.0.2] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [4.0.1] - 2026-11-14

### Changed

- `/rate-limits:setup check` names the reader contract's row for a snapshot that is absent, stale or missing `rate_limits` as the owner of the reactive-only rule when it reports a fresh snapshot without `rate_limits`.

## [4.0.0] - 2026-11-13

### Changed

- **Renamed to `rate-limits`.** The install id is `rate-limits@melodic-software`, the commands are `/rate-limits` and `/rate-limits:setup`, the options `rate_limits_enabled`, `rate_limits_band` and `rate_limits_toast` (their variables `CLAUDE_PLUGIN_OPTION_RATE_LIMITS_*`), the runtime directory `~/.claude/rate-limits/` and the status tool `mcp__rate-limits__status`. The other options keep their names. Saved option values carry over under the new keys where dotfiles manages the settings; elsewhere set them again with `/plugin configure rate-limits@<marketplace>`. An opt-out saved under the earlier id, a managed policy included, no longer applies: set `rate_limits_enabled` to `false` under `rate-limits@<marketplace>`.
- `/rate-limits:setup check` reports a directory left by the plugin's earlier name as drift, and the new `/rate-limits:setup apply` merges its `stop-events.jsonl` into `~/.claude/rate-limits/stop-events.jsonl`, older records first, under the hook's own lock in both directories, then removes it unless a stop record reappeared there, which a later `apply` merges. It waits while a session still writes there, stops when the status line still runs a script from it, and removes only the files earlier releases are known to leave.
- Corrected in place: the title and the released entries [3.0.16], [3.0.0], [2.1.10], [2.1.9], [2.1.8], [2.0.10], [2.0.2], [0.17.0], [0.16.0], [0.15.0], [0.13.0], [0.12.0], [0.11.0], [0.10.4], [0.10.0], [0.8.37], [0.8.30], [0.8.24], [0.8.22], [0.8.17], [0.8.16], [0.8.14], [0.7.18], [0.7.0], [0.5.7], [0.5.6], [0.5.5], [0.4.3], [0.3.0], [0.2.1], [0.1.0], [0.8.0], [0.7.31], [0.7.30], [0.7.27], [0.7.15], [0.6.1], [0.6.0] now name the plugin `rate-limits`; entries that named a skill, command, path, environment variable or helper function removed before the rename describe it instead.

## [3.0.23] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [3.0.22] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.3.0], [0.4.2], [0.4.3], [0.7.18], [0.7.21], [0.7.24], [0.7.25], [0.7.34], [0.8.6], [0.8.8], [0.8.9], [0.8.11], [0.8.17] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

## [3.0.21] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.3.8] now name the spell-check plugin `spelling`, its current name.

## [3.0.20] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.0.19] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [3.0.18] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [3.0.17] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [3.0.16] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- The setup check's fresh-session rule for observing a changed option no longer gives "injected when this skill loads" as its reason and points at the plugins manifest reference's "Reference a saved value" section instead. In rate-limits it also drops the unpointed claims about when the module and the StopFailure hook read a changed value.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [3.0.15] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.14] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [3.0.12] - 2026-11-11

### Changed

- The options line after an approach or threshold notice now points to `/usage`.

## [3.0.11] - 2026-11-10

### Changed

- The setup skill points at the reconfiguration convention and the live plugin CLI, setup and
  mods troubleshooting sections instead of restating what each reconfiguration route prints,
  stores and rejects, what turns mods off, and how Claude Code ships Node.js. No behavior change.

## [3.0.10] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [3.0.9] - 2026-11-09

### Changed

- Internal simplification of the shared write-snapshot helper, no behavior change.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [3.0.8] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [3.0.7] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [3.0.6] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [3.0.5] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [3.0.4] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [3.0.3] - 2026-11-04

### Fixed

- The `check` line for an old Claude Code no longer prints a literal `<plugin root>` in the mods probe command. It now says to run `bash scripts/check-mod-load.sh` from the plugin root, the directory passed to `prerequisites.mjs check`, so the command runs as written.

## [3.0.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [3.0.1] - 2026-11-03

### Changed

- The README and reader contract no longer restate upstream behavior: what `--settings` can set, where mods can start processes, when an installed plugin loads, what `plugin install --config` and an uninstall do, and what upstream promises about `.oauthAccount` in `~/.claude.json` ([#12696](https://github.com/melodic-software/claude-code-plugins/issues/12696)). The guidance stays, and each item now points at the upstream section, or for `oauthAccount` records a dated check that the docs do not name it.

## [3.0.0] - 2026-11-03

### Removed

- The plugin's `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. The mods probe moved to `scripts/check-mod-load.sh`, which reports the mods floor and how to read this session's state.

## [2.1.13] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [2.1.12] - 2026-11-02

### Fixed

- The shared `hook-utils.sh` Bash command parser keeps a `#` right after the closing `)` of an
  array assignment, an extglob, `$(…)`, `$((…))`, `<(…)` or `>(…)`, or after a closing backtick,
  in its word, as Bash does, instead of reading it as a comment that hid the rest of the line.
  Those frames now stay open across `;`, `|`, `&` and newlines inside them, a `case` pattern's
  `)` no longer closes one, and `case` or `esac` inside arithmetic is read as a variable name.
- A comment, a quote of any kind, a here-doc delimiter or a here-doc body inside backticks now
  ends at the closing backtick, as in Bash; an escaped backtick does not close it, and outside a
  comment or quote it opens or closes a nested substitution whose commands are read.
- Case statements follow Bash's pattern-position rules: a pattern spelled `case` opens nothing,
  `esac` after `|` is a pattern, `case x in esac` closes on one line, and `\;;` is a word and a
  `;`, not a clause end, and a pattern word that starts with `$(…)`, a backtick or `@(…)` is
  the first pattern word. Inside an extglob or arithmetic a `#`, `<` or `>` is literal text.
- `((…) )` and `$((…) )`, which Bash re-reads as nested subshells, are read as commands with
  real redirections, not as arithmetic. The parentheses of a `[[ … =~ … ]]` regex are regex
  text, not an array assignment.
- A here-doc takes its body only at a newline on the level where it was read, so one read
  before a `$(…)`, backtick, `a=(…)` or `@(…)` that spans lines takes its body after the line
  where that construct closes; a syntax error inside `a=(…)` cancels the line's here-docs.
- For `!(x)#` and `f@()#`, where the `#` is literal with `shopt -s extglob` and a comment
  without it, the parser now reports the commands of both readings, and `HOOK_HEREDOC_BODIES`
  lists each here-doc body once, in source order.

## [2.1.11] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [2.1.10] - 2026-11-01

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).
- `/rate-limits:setup check` labels every row PASS, FAIL, INFO or UNKNOWN (UNKNOWN for a check that cannot run here), gives each FAIL one remediation line, keeps every option its own row even when all are UNKNOWN, says the module writes `rate_limits` only when its session sees subscription windows, and reads the hook source only for a finding no check step covers.

## [2.1.9] - 2026-10-30

### Fixed

- For an account with no 5-hour limit, such as a verified Ultra account, the band row no longer shows a permanent `5h -`: once a reading arrives it shows only the windows the account reports. `/rate-limits` says such a window is "not in the last response" rather than "no reading".

- The mod tests' fake file system now matches the resolved Windows path the engine passes (`D:\srv\u\...`), so they pass on Windows as well as Linux.

## [2.1.8] - 2026-10-30

### Changed

- `/rate-limits:setup` names `claude plugin configure rate-limits@<marketplace> --values-stdin` as the preferred headless way to change an option, and keeps the `claude plugin install --config` rerun as the fallback for a Claude Code release without `plugin configure`, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [2.1.7] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [2.1.6] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [2.1.5] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [2.1.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [2.1.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [2.1.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [2.1.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [2.1.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [2.0.11] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [2.0.10] - 2026-10-26

### Changed

- The band row now starts with the plugin's name, `rate-limits: 5h 3% | 7d 73%`, so the row says whose it is beside other plugins' rows.

## [2.0.9] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [2.0.8] - 2026-10-25

### Changed

- A restatement after a compaction, a resume, `/clear` or a reload states the current reading rather than the one that crossed into the level, and is not made while the reading is below that level.

### Fixed

- After an account switch the module no longer restates or sends the old account's windows. It keys the signed-in account on `.oauthAccount.accountUuid` in `.claude.json` (the email when no UUID is there), and when that changes, or a window's reset time reads more than a minute earlier than the recorded one, it drops the latched levels, pending lines, handed-off suggestions and queued toasts. When a window was past quiet or a line was still due, it sends Claude one line saying earlier lines no longer apply, with the current reading or that the new account has none yet.

## [2.0.7] - 2026-10-22

### Fixed

- The reader contract now says the plugin has 8 `userConfig` options, not 7, matching `plugin.json` and the README table.

## [2.0.6] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [2.0.5] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [2.0.4] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [2.0.3] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [2.0.2] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Upstream specifics the docs own (the mods version floor, what turns mods off, which auth exposes subscription windows, the manifest's `experimental` field, the `disable-model-invocation` field text, how Claude Code handles a bad option value) are replaced by anchored pointer records dated 2026-10-11. The plugin's `check` skill takes the floor from `prerequisites.json`.

### Fixed

- The README, reader contract and StopFailure hook comments no longer say Claude Code ignores all StopFailure output; they keep the hook side-effect-only as our decision and point at the live hooks section.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [2.0.1] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [2.0.0] - 2026-10-11

### Changed

- **Breaking:** `model_notices` replaces `rate_limit_lines_enabled` and is off by default. Off, nothing from this plugin enters Claude's context; the toast, transcript line, band row, status tool and snapshot work as before. Set `model_notices` to `true` for the approach, threshold, reset and options lines; a stored `rate_limit_lines_enabled: true` no longer applies (#7135).

### Removed

- The reader contract's orchestration fallback, which told sessions to start agent fan-out narrow when rate-limit headroom could not be observed. Unobservable headroom is now reactive-only with no sizing rule (#7135).

## [1.0.0] - 2026-10-11

### Changed

- Each approach or threshold line Claude reads is now followed by one options line: continue at the same model, effort and review depth; the user can switch accounts (claude-code-account-rotation); or schedule work for after the reset. The line also says usage never calls for lowering model, effort or review depth, and that stopping or pausing is the user's call or an opted-in loop lane's (#7118).
- The default threshold now reads as the "95% line threshold" in toasts and transcript lines, not the "95% pause edge".
- **Breaking:** the reader contract's operable floor makes pausing opt-in. Only a lane whose session environment sets `LOOP_LANE_RATE_LIMIT_PAUSE=1` pauses at 95%. Without it, a lane keeps working and reports the window and the options.

### Fixed

- Repoint documentation links whose upstream anchor or target moved, so each one lands on the section it cites again.

## [0.17.2] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.17.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.17.0] - 2026-10-07

### Changed

- **Lines to Claude state facts only.** A threshold line no longer ends "Keep working.", and the approach line names the approach mark it crossed instead of "nearing" the threshold: `rate-limits: 5-hour window at or above 90% (91% used), resets at 2026-10-03 21:00 UTC.` The operator-mode suggestion and the `/rate-limits` status reply (`92% used, at or above 90%`) follow. Thresholds, levels and when a line is sent are unchanged; the toast and transcript line shown to the person are unchanged.
- **`rate_limit_line_data` now defaults to `verdict,percent,window,reset`.** Lines to Claude carry the percent used, the window and the reset time by default, taken from the reading that crossed, so a line sent later or restating a level after compaction or `/clear` shows the percent that crossed, not the current one; set the option to `verdict,window,reset` for the earlier lines.
- **The `status` tool's description states what the tool returns and no longer says when to call it.** "Call it when the user asks about usage limits or before starting long or parallel work. Do not poll it" is replaced by the fact behind it: the figures change only when an API response arrives, and a line arrives on its own when a window rises to approach or edge or resets from edge.

## [0.16.1] - 2026-10-04

### Changed

- **The operable floor's Account switch bullet gives the current reason to read `.claude.json`.** The old reason, that a machine running only headless sessions never refreshes the snapshot file, stopped holding when the mod began writing in headless sessions. The reason now: the file names an account only as of a session's last API response, and a paused lane's Monitor ticks never write it, so after a switch it names the old account or none until a session gets a response under the new one. The rule itself is unchanged.

## [0.16.0] - 2026-10-04

### Removed

- **`/rate-limits:setup check` no longer looks for a retired statusline tee or shim.** The detector and unwire references (`skills/setup/reference/legacy-statusline-detect.md` and `unwrap-before-compose.md`), the check step that ran them, the uninstall ordering note and the evals that tested unwiring are gone, as are the README's upgrade section and the reader contract's list of files versions before 0.12.0 left behind. Installs that still wire a tee from before 0.12.0 are no longer supported: remove the shim from your `statusLine` by hand.

### Changed

- **The reader contract calls `rate-limits.json` the snapshot file, not the tee file.** The "Tee file shape" section is now "Snapshot file shape", and the operable floor's first bullet is `Snapshot file (fixed path)`. The path and every value are unchanged; a consumer that inlines the floor must take the new bullet label.
- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.15.3] - 2026-10-04

### Changed

- **The `status` tool's description says when to call it and what it returns.** It names the windows, the overall verdict and its levels, the thresholds and the spend limit, says figures come from the last API response, says to call it when the user asks about usage limits or before long or parallel work, and says not to poll it, since a line arrives when the 5-hour or 7-day window rises to approach or edge.

## [0.15.2] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.15.1] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.15.0] - 2026-10-04

### Changed

- **Lines to Claude state facts and say to keep working; none implies a pause.** An interactive session waits out a usage limit and continues on its own, so the lines drop "pause edge" and name the threshold: `rate-limits: 5-hour window at or above 95%, resets at 2026-10-03 21:00 UTC. Keep working.`, `nearing 95%`, and `5-hour window reset, now below 95%.`. Only the last threshold line of a batch ends "Keep working.". The operator-mode suggestion and the `/rate-limits` status reply (`7% used, below 95%`) follow the same wording. The toast, the notice row and the transcript line keep "pause edge", and the loop lanes' 95% pause floor is unchanged.

## [0.14.2] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.14.1] - 2026-10-04

### Changed

- **No quiet window restated.** After a compaction, a resume or `/branch`, only windows at or above the approach mark are restated; a session with only quiet windows gets nothing.
- **Debug log mirror.** Each line sent to Claude is written as sent to the debug log.
- **Shorter status tool description.**

## [0.14.0] - 2026-10-04

### Changed

- **The lane pause edge is 95%, the line threshold defaults to 95 and the approach mark to 90.** Loop lanes now pause when either window reports `used_percentage >= 95`, and Claude's lines read `at the 95% pause edge` and `nearing the 95% pause edge`. At 90 a lane stopped with a tenth of the window unused; drain-then-pause still lets in-flight work finish below 100. The marks are judgment defaults: Anthropic publishes no subscription-window warning threshold. A `rate_limit_line_threshold` or `rate_limit_approach_pct` set in settings keeps its value.

## [0.13.0] - 2026-10-04

### Added

- **A window-change toast and its option.** When a window rises from an earlier reading to the approach mark or the line threshold, or resets after reaching it, the module shows a 4-second toast such as `5h at the 90% pause edge · resets 21:00 UTC` and writes one transcript line ending `· more: /rate-limits`. A window's first reading and a restatement are never toasted, and the toast does not depend on `rate_limit_lines_enabled`. `rate_limits_toast` (default `true`) turns the toast off and keeps the transcript line.

### Changed

- **The band row is off by default.** `rate_limits_band` now defaults to `false`; a stored `true` keeps it on. The row drops the model id and shows `5h <x>% | 7d <y>%`.
- **The band command is `/rate-limits band on|off`.** The plugin-namespaced `band show|hide` command never resolved, because both guards registered the bare name `band` and the second registration replaced the first. The module now registers one command, `/rate-limits`: no argument prints each window's use, verdict and reset, the line threshold and approach mark, the band and toast state, the snapshot path and a README link; `band on` and `band off` set the row for the session, and a bare `band` toggles it. Its replies carry no plugin prefix, since Claude Code already shows them under the plugin's name. Any other command name, `/band` included, passes to the next plugin.
- **The notice row shows only off the terminal in automatic mode.** A window change draws a row above the prompt only in the Desktop app, VS Code and mobile, where toast drawing is unverified. Operator mode's notice keeps one row on every surface. The row and a shown suggestion are the person's channel for a held line, so it gets a toast and a transcript line only when the person never had either: its first offer could not show, or a survey hid the row until the line went to Claude. Each row carries the plugin name once, however many windows it names, and wraps rather than being cut off.
- **Lines to Claude carry the verdict only.** The source note is gone, for example `rate-limits: 5-hour window at the 90% pause edge, resets at 2026-10-03 21:00 UTC.`, and the approach line reads "nearing the 90% pause edge".

### Fixed

- The 0.12.0 entry and earlier README text named the plugin-namespaced `band show|hide` command, which never existed as a working command; use `/rate-limits band on|off`.

## [0.12.1] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.12.0] - 2026-10-03

### Added

- **A hooks module (`hooks/register.tsx`) that tells Claude where the rate-limit windows stand.** It needs Claude Code 2.1.287 or later. It sends Claude one line per window when the 5-hour or 7-day window approaches (85%) or reaches (90%) the pause edge and when it resets, each naming its window and carrying its verdict, at a main-thread tool result or a prompt. It restates the verdict after a compaction, `/resume` and `/branch`, and after `/clear` or a reload only for a window at the edge. A line never carries the account email or the session name, and a dip below a mark is not a reset.
- **Operator mode.** With `rate_limit_report_mode` set to `operator`, a turn a person typed gets no line; the line is offered as the prompt box's suggestion with a band notice, and one that showed but was not taken goes to Claude at the next turn no person started.
- **A band row and a status tool.** The band shows `[<model>] 5h <x>% | 7d <y>%` above the prompt, with the plugin-namespaced `band` command to show or hide it for a session. `mcp__rate-limits__status` answers with every window the last API response reported, a gateway's `spend_limit` included.
- **Snapshot writes from every session that runs the module, headless ones included.** The module writes `~/.claude/rate-limits/rate-limits.json` through `lib/write-snapshot.mjs`, the shared atomic writer: at once when a window moves a whole point, appears, leaves or resets, otherwise at most once every 300 seconds across the machine, and never from a turn a task notification started. An event that writes nothing starts no process. A failed write is tried again at the next event. After `/branch` the file takes the new session's id at the first write. The account is written only when the identity read at the last API response equals the one read at the write.
- **Six options beside `rate_limits_enabled`:** `rate_limit_lines_enabled`, `rate_limit_report_mode`, `rate_limit_line_threshold`, `rate_limit_approach_pct`, `rate_limit_line_data` and `rate_limits_band`. A threshold or approach mark outside 1 to 100, or line data with an unknown item, reads as the default with one transcript line, so an out-of-range value does not stop the module loading.
- **Setup finds a retired statusline tee.** `/rate-limits:setup check` looks for tee stamps newer than this version's install, cached versions that still hold a tee, and the routes that reach one, then prints the steps to unwire it: the `statusLine` command with only the guard shims removed, the wrapper-script lines, the leftover files to delete, and the restart. It never edits settings or scripts.

### Changed

- `/rate-limits:setup` is check-only (`[check]`): with the tee gone it has nothing to write. It reports node, whether the module runs in this session, the snapshot's freshness, the StopFailure hook and every option's effective value.
- The plugin's `check` skill and `prerequisites.json` drop jq: no part of the plugin needs it now.
- The `rate_limits_enabled` description names what it switches now: the StopFailure hook and the module's snapshot writes.
- The reader contract names the module as the writer and states its write rules, the helper's lock and temp names, and the files earlier versions left behind. The operable floor block is unchanged.

### Removed

- **The statusline tee, the shim, the compose script, the bench and their tests.** The module does their job, so no status line wrapping, spool, unchanged-reading floor variable or async switch variable remains. The setup action that installed the shim is gone with it.

### Upgrading

Run `/rate-limits:setup` after updating and follow the unwire steps it prints, so an old tee stops writing beside the module and your own status line keeps running unchanged. Then restart sessions and lanes started before the update. The files a tee left (`.last-write`, `spool/`, `.tee-disabled`, `.statusline-tee-path`, `bin/statusline-shim.sh`) are safe to delete once it is unwired.

## [0.11.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.11.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.11.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.11.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names the plugin's `check` skill and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.

## [0.10.10] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `legacy-statusline-detect.md`, `unwrap-before-compose.md` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks and skills.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.10.9] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.10.8] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.10.7] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.10.6] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.10.5] - 2026-10-02

### Changed

- The reader contract's consumer list names the `source-control` `pull-request` watch handoff,
  which inlines the floor to check the windows before starting a PR watcher.

## [0.10.4] - 2026-10-02

### Changed

- `rate_limits_enabled` is titled `Rate-limit stop hook and statusline tee`, naming what it
  turns on, per the plugin-option-naming convention (`docs/conventions/plugin-option-naming/`).
  No key, type or default changed.

## [0.10.3] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`. The `setup` body now states
  that no argument runs the check.

## [0.10.2] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.10.1] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library (comment wording only, no behavior change).

## [0.10.0] - 2026-10-01

### Added

- **The plugin's `check` skill reads whether `node` and `jq` resolve for the rate-limits hook and statusline tee.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `node` and `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.9.4] - 2026-10-01

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.9.3] - 2026-09-30

### Fixed

- **`setup` spokes no longer name `compose-statusline-wiring.sh` and `statusline-shim.sh` through the literal plugin-root token.** The token is not substituted in a `reference/` file, so a command copied from one resolved to nothing. The paths now read `<plugin-root>/scripts/...`, and the skill gains a `## Spoke paths` section saying `<plugin-root>` is the plugin root directory.

## [0.9.2] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.9.1] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.9.0] - 2026-09-29

### Changed

- **The reader contract requires a paused consumer to drop a latched pause on an account switch.** The Operable floor block gains an `Account switch` bullet: a consumer MUST read `.oauthAccount.emailAddress` from `.claude.json` directly at pause entry and on every re-evaluation, and when it differs from the latched account it re-evaluates against the new account's windows: below 90 it drops the latch and resumes, at or above 90 it re-latches, and with no fresh snapshot that attributes the new account the windows are unknown, so it drops the latch and runs reactive-only. The latched account is the `account.email` of the snapshot that tripped the pause, and a snapshot without one leaves the pause unattributed. An unreadable or absent state file keeps the latch. The Invariants and boundaries paragraph and the recheck trigger name the dependency on that internal key, and the multi-account README bullet describes the lane behavior.

## [0.8.38] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.8.37] - 2026-09-29

### Changed

- `bench/trace-probe.sh --count` reports how many processes each tee render shape spawns before the wrapped statusline runs, and `bench/bench.test.sh` asserts the non-elected renders spawn none. The bench README records the counts (0 on the render path, 5 to 12 on the elected drain, which runs once per drain interval), so the tee needed no diet ([#4676](https://github.com/melodic-software/claude-code-plugins/issues/4676)). The tee itself is unchanged.
- Corrected the 0.8.29, 0.8.31, 0.8.33, 0.8.34 and 0.8.35 entries: each was a shared launcher or hook-utils.sh sync with no change to this plugin.
- Declared Node.js as a requirement: the README lists it and `/rate-limits:setup check` probes it, because the `StopFailure` hook launches through `node hooks/exec-bash.mjs` and does not run without it.

## [0.8.36] - 2026-09-28

### Fixed

- The statusline tee's writer lock (`.rate-limits.json.lock`) and drain lock (`spool/.drain.lock`) are now files created with bash `noclobber` (an `O_EXCL` open) instead of `mkdir` directories. uutils `mkdir` (Ubuntu 25.10+) is not atomic, so two racing writers could both take the lock. Stale-lock steal keeps its one- and two-minute age floors and also clears a lock directory left by an older version. Taking a lock no longer spawns a process; releasing one still runs `rm`.

## [0.8.35] - 2026-09-28

### Changed

- hook-utils.sh synced; no change to this plugin's hook.

## [0.8.34] - 2026-09-28

### Fixed

- hook-utils.sh synced; no change to this plugin's hook.

## [0.8.33] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.8.32] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.8.31] - 2026-09-28

### Changed

- hook-utils.sh synced; no change to this plugin's hook.

## [0.8.30] - 2026-09-27

### Fixed

- **Statusline shim: a cache miss runs the installed tee, not the first equal-mtime copy.** On a
  miss the shim used to pick the newest tee by mtime, and plugin cache copies can carry equal
  mtimes, so `-nt` never fired and the first glob match won: a verifier traced 0.8.1 running while
  0.8.9 was installed. A miss now ranks the version directory `installed_plugins.json` names as an
  `installPath` first (a `/` or JSON-escaped `\\` path), then compares dotted-number version names
  by value, so 0.10.0 beats 0.9.0, and keeps the mtime order for any other pair, including a
  symlinked development checkout. The record is read with one builtin `read`, on a miss that finds
  a second live candidate only; a cache hit is unchanged (four stat tests, no fork), and a record the match cannot read ranks every
  candidate the same. With two marketplaces shipping this plugin, the one the record names now wins
  a miss. Shim revision 5; re-run the setup skill's shim install to refresh the installed copy
  (#4676).

## [0.8.29] - 2026-09-27

### Changed

- hook-utils.sh synced; no change to this plugin's hook.

## [0.8.28] - 2026-09-27

### Changed

- **`setup` probes `jq` at load time.** The `command -v jq` check runs as pre-computed context, so
  `check` reads the result instead of making a Bash call. The FAIL rules are unchanged, a
  policy-disabled injection falls back to the Bash probe, and any post-remediation re-check
  still probes live.

## [0.8.27] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.8.26] - 2026-09-24

### Changed

- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.8.25] - 2026-09-24

### Fixed

- `scripts/statusline-shim.test.sh` (`run_env`) feeds the shim from a payload file instead of a pipe or a here-string. The shim with nothing to run exits before reading stdin, so a pipe writer failed on the closed read end (`pipefail` failed the case intermittently, #4458), and a here-string appends a trailing newline the byte-transparency assertions must not see. Test only; nothing the plugin ships changes.

## [0.8.24] - 2026-09-24

### Changed

- Hook registrations run `hooks/record-rate-limit-stop.sh` through `bash` with `"shell": "bash"`,
  the #4421 shape, so each fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang)
  before bash. Hook behavior is unchanged (#4442).
- `record-rate-limit-stop.sh` reads its `rate_limits_enabled` switch before it sources
  `hook-utils.sh`, so a disabled hook exits without parsing the library. Enabled behavior is
  unchanged.

## [0.8.23] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.8.22] - 2026-09-22

### Changed

- `statusline-shim.sh` resolves the tee once and caches the resolved path in `.statusline-tee-path` under the plugin's operator-home directory, anchored on the effective configuration directory. Every later render revalidates that one path with builtins (shape, existence, version directory not a symlink, no `.orphaned_at`) instead of globbing `plugins/cache/*/rate-limits/*/scripts/statusline-tee.sh`, whose first segment expands over every marketplace directory in the cache. Measured on a fixture cache of 171 marketplace directories (12 real plus 159 orphan `temp_*` clones, each holding a copy of this plugin), counting shell operations rather than wall-clock time because the measuring host's own noise floor spans an order of magnitude: one render executed 171 glob-loop file tests before and 2 after, and 1073 traced shell operations before against 38 on a steady render. A cache miss costs 9 traced operations more than the old shim, so the cache never meaningfully exceeds what it replaces, and only on a miss. Nothing is written on a reuse, and nothing is written at all when no tee resolves, so an uninstalled plugin still costs what it did before. An empty, torn, or stale cache file re-resolves rather than misdirecting the exec.
- `statusline-shim.sh` never caches a resolution whose version directory is a symlink, and rejects one on read as well. A symlinked development checkout is never marked orphaned and never pruned (plugins reference, "Plugin caching and file resolution"), so no other invalidator could ever clear it and a cached one would pin the checkout permanently. Rejecting it on read alone would be worse than no cache: the glob would re-elect the same symlink and rewrite the file on every render. Skipping the write keeps those operators on exactly the previous resolution behavior and cost. Known gap: on Windows an unprivileged development checkout is often a junction rather than a symlink, `-L` does not report a junction, and whether Claude Code also never-orphans a junctioned version entry is unverified.
- `statusline-shim.sh` rejects a cached path carrying a `.` or `..` segment. Without `dotglob` the resolving glob's `*` matches no leading dot, so such a path is one the glob could not have produced; a pair of them reaches above the cache root, and `..` also disarms the symlink check structurally, since a version directory spelled `<something>/..` is never itself a link. The write also skips a cache file that is already a symlink, rather than truncating through it.
- Behavior the cache makes worse, accepted deliberately: installing this plugin from a second marketplace while an un-orphaned copy from the first is cached leaves the first resolved, because nothing orphans it and a cache hit never runs the cross-marketplace mtime comparison. The second takes over once the first is orphaned or pruned, or once the cache file is deleted, which the reader contract already says is safe. Re-globbing often enough to notice a second marketplace is the whole cost the cache exists to avoid, and no cheap invalidator distinguishes the case.
- The setup skill's uninstall procedure names the cache file for an operator running a relocated `CLAUDE_CONFIG_DIR`, where it sits beside the relocated plugin cache rather than under `~/.claude/rate-limits/`.
- **Operators should re-run the setup skill's shim install.** The installed copy at `bin/statusline-shim.sh` in the plugin's runtime directory is byte-identical to the shipped source by contract, so `setup check` reports it as drifted until it is refreshed. The stale copy keeps working; it just keeps globbing. The shim revision marker moves 3 to 4, and the `>= 3` capability ladder `setup check` reads is unchanged, because this revision adds cost savings rather than behavior.

## [0.8.21] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.8.20]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.8.19]

### Changed

- `bench.test.sh` gates its five lane cases on `BENCH_LANES`. Without it the suite runs only the lib-helper assertions and prints a `SKIP:` line naming the coverage that did not run; `BENCH_LANES=1` runs every case, locally or through `ci.yml`'s `bench_lanes` dispatch input.

## [0.8.18]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.8.17]

### Changed

- The context-usage statusline, compose-wiring, and context-zone test suites route repeated invocations through their existing run helpers, and the registered rate-limits and plugin-quality twins of the two canonical suites carry the same change.

## [0.8.16]

### Changed

- The rate-limits statusline and record-rate-limit-stop test suites route their repeated tee, CRLF shim, and config-dir invocations through shared run helpers and a record counter, with no change to any assertion.

## [0.8.15]

### Changed

- Drop the unused positional floor override and the redundant array seed in the bench library and replace the single-use cleanup wrapper with an exit trap in its suite (behavior unchanged).

## [0.8.14]

### Changed

- compose-statusline-wiring.sh reuses its shim-prefix recognizer when peeling a prefix and returns its syntax and shell tests directly; the compose, context-zone and statusline test suites read fixture files without a cat fork and share the mv shim builder; rate-limits's statusline-tee.sh resolves the tee enablement verdict once instead of in three branches. Synced copies refreshed. No behavior change.

## [0.8.13]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.8.12]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.8.11]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by
  `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never
  hand-edited. The block no longer needs the ignore marker that exempted it from the repository's
  em-dash gate, so that marker is gone as well.

- **`skills/setup/reference/legacy-statusline-detect.md` follows its canonical copy.** That file is
  held byte-identical with `context-usage`'s by `scripts/sync-legacy-statusline-detect.sh`, and the
  em-dash purge rewrote the canonical side first. Synced with that script rather than edited here,
  so the pair matches again. The heading is the only line that moved; the classification rules are
  unchanged.
- **The plugin's prose drops its em dashes.** Four surfaces were rewritten: this changelog,
  `reference/reader-contract.md`, `bench/README.md`, and `skills/setup/SKILL.md`. Wording only,
  with no change to any lane, threshold, or statusline behavior. The operable-floor block in
  `reference/reader-contract.md` carried no em dash and is byte-identical, so the six consumers
  `scripts/check-loop-lane-floor-drift.sh` compares against it still match. The reader contract's
  H1 lost a dashed separator and so changed anchor; nothing linked to it. The released sections
  corrected in place are 0.7.36, 0.7.33, 0.7.8, 0.7.7, 0.7.4, 0.7.0, 0.6.1, 0.6.0, 0.5.8, 0.5.7,
  0.5.5, 0.5.4, 0.5.3, 0.5.2, 0.5.1, 0.5.0, 0.4.4, 0.4.3, 0.4.2, 0.4.0, 0.3.7, 0.3.6, 0.3.5,
  0.3.4, 0.3.3, 0.3.1, 0.3.0, 0.2.1, 0.2.0, and 0.1.0: their wording changed, their facts did not.
- **`reference/reader-contract.md` says what the scope column decides instead of calling it
  load-bearing.** It now reads "the scope column decides how far a failure reaches", which names
  the thing the reader needs to use the table.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends
  `CHANGELOG.md`, `reference/reader-contract.md`, `bench/README.md`, and every `skills/*/SKILL.md`.

## [0.8.10]

### Changed

- **Vendored `hook-utils.sh` refresh.** The shared library gained one exit arm
  (`hook::finish`) and one ceiling-bounded parent walk (`hook::walk_up_to`),
  and retired seven value-printing helpers whose whole body called their
  caller-writes-to-a-variable twin, so each call site stops paying a subshell
  fork for a value the shell already has. This plugin's own hooks are
  unchanged; the version moves so consumers receive the library.

## [0.8.9]

### Fixed

- `scripts/compose-statusline-wiring.sh` wraps a renderer whose first word is a shell keyword
  (`! false`, `[[ -f file ]]`) in `sh -c`, matching builtins. Both keyword renderers are also
  covered by the idempotency table, so a re-run cannot stack a second adapter. Synced from
  context-usage.

## [0.8.8]

### Fixed

- `scripts/compose-statusline-wiring.sh` treats unquoted POSIX grouping operators `(` and `)` as top-level control operators, so a renderer such as `(printf hi)` is wrapped in `sh -c` instead of being emitted as ARGV words the outer shell rejects. Synced from context-usage.

## [0.8.7]

### Changed

- Dated the experimental-Monitors claim in the reader contract against the plugins reference (prompt-audit follow-up F6)

## [0.8.6]

### Changed

- setup: adds `scripts/compose-statusline-wiring.sh`, the statusline peel-and-wrap transform as a script, with the escape round trip and the re-compose idempotency assertion inside it and a 69-case test beside it; byte-identical with context-usage and registered in the cross-plugin source registry (prompt-audit follow-up F15)
- setup: `reference/unwrap-before-compose.md` shrinks to that script's argument and exit-code contract, its invocation, and the three judgments it leaves to the skill; step 6 of `check` calls it instead of escaping and round-tripping the command by hand (prompt-audit follow-up F15)
- setup evals: the five cases that checked the peel and wrap arithmetic now check that the skill invokes the script and reports its result, keeping their ids and names (prompt-audit follow-up F15)
- reference/reader-contract.md: repairs the tee-file paragraph, where a stray list break split "temp file + rename" across a paragraph boundary and left the sentence unclosed (prompt-audit follow-up F2)

## [0.8.5]

### Changed

- **Vendored `hook-utils.sh` tells a hook payload cut short at EOF from
  stdin that is not JSON.** `hook::buffer_stdin` returns a new rc 3 when
  what arrived is a well-formed JSON prefix and the pipe then closed (jq's
  own "Unfinished" parse verdict on an end-of-file read), and rc 2 as before
  for text that never parsed and for a pipe that stayed open past the idle
  bound with an incomplete document (the "timed out before a complete JSON
  payload" line is unchanged; a stall stays fail-closed). New
  `hook::stdin_cut_short_notice` emits the exit-0 notice for callers that
  block on rc 2. The successful stdin path still probes with a direct
  `printf | jq` (no stderr-capturing subshell); the diagnostic jq runs only
  after that probe has failed. None of this plugin's hooks branches on which
  non-zero status the read returned, so their behavior is unchanged; the
  copy is bumped because `scripts/sync-hook-utils.sh` keeps every carrying
  plugin byte-identical.

## [0.8.4]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks in the command tokenizer
  and path helpers.** `hook::bash_parse_segments` walks `${cmd:i:1}` instead of
  `read -N1` from a process substitution, and `$'…'` bodies decode through
  `ansi_c_decode_to` (`printf -v`) instead of `$(ansi_c_decode)`. `repo_root`
  and `repo_relative_path` gain `_to` forms so a caller does not pay a capture
  subshell around the necessary git process or around builtins-only work.
  GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 5 plain parses plus 5 with a `$'…'` word: 15 clones → 0. Tokenizer
  argv, unresolved-root fallback, and relative-path redaction are unchanged.

## [0.8.3]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks on the stdin and notice
  paths.** `hook::json_escape` no longer pipes through `tr`; `hook::emit_channels`
  writes through `json_escape_to` instead of `$(json_escape)`; the fractional
  `read -t` slice uses a Bash 4+ version check (CHANGES bash-4.0-alpha)
  instead of a TMPDIR probe file; `notice_once`
  reads the marker with `read` and creates or prunes the skip-notice directory
  once per process. GNU Bash runs command substitution in a subshell even for
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 20 calls: `json_escape` 60→0 creations (20 `tr` execs→0);
  `emit_channels` 240→0; `resolve_read_slice_to` 20→0; `notice_once` 79→3.
  Per `buffer_stdin_to` fire: 4→3 creations; PATH-visible `jq` execs unchanged.
  Notice JSON, timeout resolution, and skip-notice latching are unchanged.

## [0.8.2]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.8.1]

### Changed

- **Production hooks locate the hook directory with parameter expansion, not `dirname`.**
  GNU Bash forks a subshell for every command substitution even when the body is a
  builtin (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash that fork
  is a process. `${BASH_SOURCE[0]%/*}` equals `dirname` for every shape BASH_SOURCE
  takes; the fallback covers a bare filename, where the strip is a no-op and
  dirname answers `.`. What the hook checks is unchanged.

## [0.8.0]

### Added

- **The tee snapshot names the account whose windows it carries.** The drain stamps
  `account: {"email": "<address>"}` at the top level, read from Claude Code's own
  `.oauthAccount.emailAddress` in `${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json`. A reader can now tell
  whether a snapshot describes the account it is running under, which is the writer-side half of the
  account-identity design. Reader-side invalidation of latched state and the lane-floor re-audit are
  not built, so the multi-account gap narrows rather than closes.

  **Mislabeling is worse than absence, so the field is omitted in four cases:** the state file is
  missing, unreadable, or holds no email-shaped value; the stdin payload already carried a top-level
  `account*` key (that one wins, and the writer adds nothing beside it); the state file is not
  **strictly older** than the chosen record's spool file, which means a switch may have happened
  between the observation and the flush; or the writer ran on a path with no spool to date that
  comparison against (the tee's async switch variable set to 1, or bash below 4.2). Statusline output and exit codes are
  unchanged in every case, as they are for every other tee outcome.

  **Strictly older, so an equal timestamp omits.** Mtime resolution is coarse on several
  filesystems this writer runs on, and there a login that rewrites the state file inside the same
  tick as the observation is indistinguishable from one that happened later. Admitting the equal
  case would attach the new account's address to the old account's windows, which is exactly the
  misattribution the guard exists to refuse, so equality is treated as a possible switch. A missing
  spool file still omits, so the degenerate inputs stay on the same side.

  **Cost is one process per 30-second drain, and the render path stays fork-free** (the zero-fork
  trace case still passes). Mechanism measured on the target desktop, 2026-09-04, against an 88 KB
  state file: bash `$(<file)` plus parameter-expansion extraction 3.6–4.0 s, unusable on any path;
  `jq -r` over stdin 35 ms; `claude auth status --json` 175 ms. Bash opens the file and jq reads
  stdin, so the Windows MSYS-path limitation that keeps every other file out of jq's argv does not
  apply. The batch jq pass gained two output lines for this: the chosen record's shard name, which
  is what the staleness comparison dates against, and a structural `keys_unsorted` test for an
  existing account key, asked the same way the window-bearing verdict is asked with `has()` rather
  than as a substring scan.

  `.oauthAccount.emailAddress` is **internal CLI state**, not a documented surface: the reader
  contract carries it as a recheck trigger, and the untrusted-value rule applies to the field
  unchanged. **The value is judged on its codepoints inside jq, before it leaves the parser**:
  3 to 254 of them, none below 32 and none equal to 34, 92, or 127, and at least one `@`. Judging
  it after the value crossed into bash would not hold: command substitution strips embedded null
  bytes and trailing newlines, so an address carrying a JSON-escaped control character would arrive
  clean and be injected, and the snapshot would name an address the state file never held. The
  equivalent bash tests are kept as a second line of defense. Either way this is a shape whitelist,
  not an assertion that the address is real. (Refs #1218)

### Fixed

- **A native jq's CRLF no longer decides which of the tee's own verdicts is readable.** Every line
  after the payload in the shared jq pass is now CR-stripped in the tee's jq-line helper. A native jq
  on Windows terminates its output lines with CRLF and `read -r` splits on LF only, so a token line
  arrived as `true\r` and compared equal to nothing; only the LAST line was reliably clean, because
  MSYS command substitution drops the trailing CRLF. Which verdict was correct therefore depended on
  how many lines the pass emitted and on whether the enablement verdict was empty. With an empty
  verdict the window-bearing token was clean and the verdict was not, and with a configured verdict
  the reverse. Adding two lines for the account field would have left both wrong, which is how this
  surfaced. The payload keeps its CR deliberately: the snapshot's bytes stay what jq wrote, and the
  no-change compare already normalizes its key rather than the payload. Invisible on a Linux runner,
  where jq emits LF; a case driven by the suite's existing CRLF `jq` shim now covers it on every
  platform.

### Changed

- **The operable floor's staleness bullet no longer claims the file carries no account identifier.**
  Amended in `reference/reader-contract.md` and in all six inlined copies in the same change, which
  `scripts/check-loop-lane-floor-drift.sh` proves moved together. A write is still the signal that
  the windows changed under you; it is no longer the *only* one.

## [0.7.35]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.7.34]

### Changed

- setup: dropped the ADR rationale for the bespoke legacy detection, restated the compose warning
  as the present-tense failure it prevents, and lowercased the all-caps emphasis.
- setup: the shared `legacy-statusline-detect.md` and `unwrap-before-compose.md` spokes drop the
  wrong `< 0.2.0` shim boundary, the ADR rationale, the incident narration, and the all-caps
  emphasis; edited at the context-usage source and re-synced.
- reference/reader-contract.md: replaced the `TODO(#1218)` tracker pointer with a present-tense
  statement of the account-identity gap, and replaced the hardcoded consumer counts with a pointer
  to the drift-check registry that owns the roster.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.33]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.7.32]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.7.31]

### Changed

- **The statusline tee's five copies of the stamp-read idiom became one
  stamp-reading helper.** Every one of the five sites is on a render path,
  so the helper is builtins throughout and no call site pays a process. The
  validation is the half that matters and is now spelled once: bash evaluates
  the TEXT of an arithmetic operand, so an unvalidated stamp shaped like
  `a[$(cmd)]` would run `cmd` on every render. Spawn counts were measured with
  `strace` on every path rather than assumed, and no path increased.
- **The Stop hook's rotation drops a fork and merges two cleanup paths.**
  `rotate_events` piped `wc -l` through `tr -d ' \r'` to strip BSD padding and a
  Windows CR; a parameter expansion does the same on a hook that fires on every
  stop. The `tail`-then-`mv` pair had one cleanup arm per failure; a failing
  `tail` leaves the redirection's empty temp and a failing `mv` leaves the
  written one, while a successful `mv` has already consumed it, so one `rm -f`
  after the combined success test covers both. Rotation threshold, retained
  record count and exit status are unchanged.
- **`bench.test.sh` folds two failing-render cases into `expect_render_abort`.**
  Both lanes are now checked the same way against the same bad entry, which is
  what the pair was asserting.

## [0.7.30]

### Changed

- **The tee's spool dispatcher derives its spool path instead of repeating it.** The
  two paths were declared in one `local` statement that spelled the parent
  directory out twice; `dir` is now declared first and `spool` derived from it.
  The single-statement form was safe only because it repeated the literal: bash
  does not expand a same-statement `local` assignment, so deriving `spool` from
  `$dir` in that same statement would have left it empty and, under this file's
  `set -u`, killed the statusline with an unbound-variable error on every render.
  Verified by building that failing variant and running it. Hot-path cost is
  unchanged, measured with `strace`: identical execve, clone and openat counts
  across three modes, cold and primed, with the full syscall multiset matching.
  Emitted bytes byte-identical across 27 artifact comparisons.
- **Test and comment tidyings.** `statusline-tee.test.sh` collapses four copies
  of a find-and-count pipeline into one helper, mutation-tested at all four call
  sites including a plausible off-by-one. Five comments in `statusline-tee.sh`
  and `bench.test.sh` drop history narration for the present-tense mechanism,
  each rewritten claim executed rather than assumed, with every measurement kept.

## [0.7.29]

### Changed

- **The statusline-tee cancellation cases park their `mv` shim for two seconds
  instead of ten.** Bash defers the TERM trap until the foreground `mv`
  returns, so the shim's own sleep was the floor for both cancellation cases
  and the suite spent most of its wall time waiting on a delay that proved
  nothing. Two seconds exercises the same cancellation window behind the same
  readiness marker. Test-side only; no hook, script or shipped behavior
  changes.

## [0.7.28]

### Changed

- **Vendored `hook-utils.sh` builds the telemetry envelope and reads `file_path`
  with shell builtins.** `hook::emit_telemetry` no longer spawns two jq
  processes, a mktemp and an rm per run: the envelope is assembled in the shell
  as one compact line (the same document jq produced, now `jq -c` shaped), with
  jq kept only as the fallback for a data object the builtin compactor cannot
  prove. `hook::read_file_path` takes `.tool_input.file_path` without jq on the
  well-formed payload shape and resolves the file, project root and temp roots
  with one batched `realpath` instead of one process each. Same verdicts, same
  emitted path, same sink record; phase 4b of the hook-performance program
  (#3623). The copy is bumped because `scripts/sync-hook-utils.sh` keeps every
  carrying plugin byte-identical.

## [0.7.27]

### Changed

- **`statusline-tee.sh` skips the snapshot rename when nothing changed, and sweeps the spool on a
  cadence.** Profiling the wired render path found nothing left to cut there: the spool has made
  every non-elected refresh fork-free, which the suite already asserted by tracing one, so the whole
  remaining cost sits in the drain that runs once per cadence. That drain spent ten process
  creations every time regardless of whether the payload had moved. Two cuts. A refresh whose body
  is byte-identical to the snapshot on disk, `captured_at` aside, now takes no lock, stages no temp
  file and performs no rename. And the spool's 15-minute record sweep moved to a 5-minute cadence,
  since it was spending a `find` twice a minute to enforce a fifteen-minute floor. The deterministic
  result is the process count: a drain on an unchanged payload runs three external commands where it
  ran seven, losing the rename, the snapshot lock's `mkdir` and `rmdir`, and the sweep's `find`.
  Timed on Windows/MSYS with both tees interleaved in one loop so they meet the same load, the drain
  falls from 8 to 10 spawn-equivalents over the bare render down to 5 to 6, across two runs of 12
  trials whose spawn floors were 57 ms and 45 ms. The steady render is unchanged, 1.2 against 1.1
  spawn-equivalents on the same runs, well inside a bar of 2, because the spool already left it
  nothing to cut.
- **The no-change skip is bounded, because the staleness rule is written against `captured_at`.**
  `reference/reader-contract.md` makes a snapshot stale on a `captured_at` older than ten minutes
  and says explicitly that the rule reads that field and never the file's mtime. An unbounded skip
  would therefore starve `captured_at` on a machine whose windows are genuinely fresh but unmoving,
  one idle session with `refreshInterval` still ticking, and silently demote the whole guard to
  reactive-only: the same damage the windowless-writer preservation check exists to prevent,
  arriving through a different door. A `.last-write` stamp, written with a builtin after a
  successful rename, caps the skip at half the staleness budget. The compare runs before the lock,
  since a compare under the lock would already have paid two of the three processes it avoids, and
  after the temp sweep, so a refresh that skips its write still reclaims a killed session's orphan.
  A trailing CR is stripped from both sides of the comparison: a native `jq` on Windows ends its
  lines with CRLF, so the payload line keeps its CR under `read -r` and carries it into the file,
  while what the read-back side holds depends on the bash build (MSYS bash drops a trailing CRLF
  from `$(<file)`, a POSIX bash keeps the CR) and on which `jq` wrote the snapshot on disk. Any of
  those leaves a CR on one side only, and the two sides would never have compared equal on the one
  platform the skip exists for. The bytes the writer emits are unchanged. The atomic
  temp-plus-rename write, its `EACCES` retry, and both lock disciplines are untouched, and the same
  payload fed to this tee and to the previous one writes snapshots identical under
  `jq -S 'del(.captured_at)'`.
- **Every tuning knob is validated before it reaches bash arithmetic.** Bash evaluates the text of
  an arithmetic operand, so `(( now - last < $KNOB ))` with an unvalidated environment value shaped
  like `BASH_VERSINFO[$(cmd)0]` runs `cmd` on every render. The tee's unchanged-reading floor,
  sweep interval and disabled-recheck variables are now checked against `^[0-9]+$` and
  fall back to their defaults otherwise, exactly as its drain interval variable and every stamp read
  from disk already were. The check is a builtin, so the traced zero-fork render path is unchanged.
- **The reader contract and README describe the bounded skip.** Both had kept the earlier promise
  that the snapshot trails the newest refresh by at most 30 seconds, and the script header still
  said every refresh writes. They now say what holds: a changed payload reaches the snapshot within
  the drain cadence, an unchanged one may leave the file and its `captured_at` untouched for up to
  the 300-second floor, and the staleness rule itself is unchanged.
- **Nine new suite cases.** The skip fires on an identical payload inside the floor, does not
  misfire on a changed one, expires with the floor so `captured_at` stays fresh, and the spool sweep
  honors its cadence while still reclaiming a dead session's aged record. Proven by mtime against a
  sentinel rather than by content, since the body a skipped refresh would have written is by
  definition byte-identical to the one already there. Each of the three environment knobs is fed a
  value that would create a file if it ever reached the arithmetic, and the suite asserts the file
  is absent, the default behavior holds, and the passthrough survives; the shape subscripts an
  array bash always sets, because a shape that merely aborted the shell under `set -u` would leave
  every file untouched and pass vacuously. And a PATH `jq` shim that re-emits CRLF line endings
  proves the skip still fires with a CR on the payload side only and on the disk side only.

## [0.7.26]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.7.25]

### Changed

- **setup: unwrap-before-compose matches context-usage, then shares the spoke.** The inline
  shell-syntax guard treated bare quoting as a wrap trigger, the bug context-usage already
  fixed with `type -P` / `type -t`. Peel and wrap rules now live in
  `reference/unwrap-before-compose.md`, synced byte-identical from context-usage.

## [0.7.24]

### Changed

- setup's legacy-statusline detection (shim-revision ladder, legacy version-pinned wiring) moves to the shared synced spoke reference/legacy-statusline-detect.md, synced from context-usage, with a machine-scope bespoke rationale (customization-consistency Phase 2c)

## [0.7.23]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.7.22]

### Changed

- **`reference/reader-contract.md` gains an observable recheck trigger.** The file carried dated
  claims about the statusline `rate_limits` payload with no stated event obliging re-derivation. It
  now names them: the `statusline` doc changing its `rate_limits` schema, or Claude Code shipping
  statusline wiring or a persistent filesystem in cloud and remote-session containers, which is the
  event the file's own "Documented residual" section already treats as the path to proactive mode.
  Additive only.

## [0.7.21]

### Fixed

- **`statusline-tee.sh` passes payloads over 1MiB through to the wrapped statusline intact.** The
  stdin reader was a single bounded `read -N 1048576`, so anything past the first 1MiB never
  reached the wrapped command. Ported the sibling context-usage tee's builtin-only
  read-until-EOF loop, keeping the documented stalled-pipe timeout boundary; a new suite case
  proves a 1.5MB payload reaches the wrapped command byte-for-byte and is still teed. Zero new
  processes: the suite's zero-fork xtrace assertions still pass and the bench spawn floor is
  unchanged.

### Changed

- **`statusline-tee.sh` hardens its snapshot temp write.** The temp name gains a second `$RANDOM`
  of entropy and the write happens under `set -o noclobber` inside the existing umask subshell,
  so a pre-planted symlink at the temp path is refused instead of followed. The chmod-700
  directory, trap reclaim, and mv-retry machinery are unchanged. Ported from the context-usage
  sibling. Suite grows from 96 to 98 checks, all passing.

## [0.7.20]

### Changed

- **Vendored `hook-utils.sh` gained `hook::repo_relative_path`.** The shared lib
  now owns the repo-relative path computation twelve sibling hooks had each
  hand-copied, together with the absolute-path degrade only four of those twelve
  copies carried (#1133). This plugin's hooks do not call it; the copy is bumped
  because `scripts/sync-hook-utils.sh` keeps every carrying plugin
  byte-identical.

## [0.7.19]

### Added

- **The inline-floor mandate is enforced instead of asserted.** `scripts/check-loop-lane-floor-drift.sh`
  in the marketplace repository extracts the "Operable floor" block from this file and compares it
  against an explicit registry of the six surfaces that inline it, running as the
  `loop-lane-floor-drift-gate` CI lane. The `Consumers` section now names that check and the three
  non-lane consumers it covers. Nothing enforced the mandate before: the general copy-drift gate
  skips `SKILL.md` by basename and clusters copies by identical path-within-plugin, and these six
  sit at six unrelated paths.
- **The same check also discovers copies nobody registered.** Before comparing anything it scans
  every tracked file for the floor's opening bullet and fails on any carrier outside its registry,
  so a seventh consumer inlining this block cannot sit unwatched until the next contract change
  strands it. The registry stays, because it carries each consumer's comparison mode.
- **Why this lands after 0.7.18 rather than with it.** 0.7.18 reconciled the drift by hand, from the
  other direction, while this check was in review. That is the argument for the check rather than an
  objection to it: the same two sentence breaks were found and repaired twice, independently, weeks
  apart, because nothing was watching the block. The floor block is unchanged here; 0.7.18's
  wording stands as the one this gate now holds every copy to.

### Changed

- **`setup`'s tee-freshness probe stops restating the staleness window.** Step 4 named the
  10-minute value inline, which is a copy of a floor constant sitting outside the block the drift
  check compares, so nothing would have moved it if the contract changed. It now points at the
  operable floor for the value. Same probe, same verdicts.

## [0.7.18]

### Changed

- **Rate-limits inline floor restored to byte-identity.** The loop-lane convention requires the
  floor's values identical across the three consuming lanes; hashing those three plus the reader
  contract they cite and `extract-ssot`'s orchestrated-mode consumer found two distinct texts. The
  drift traces to two de-slop shards, which made the same two substitutions and so produced one
  drifted form rather than two; one of those substitutions replaced a clause-joining dash with a
  comma and left a splice. All five carriers now hash identically on an em-dash-free, grammatical
  form. Whole-repo extract-ssot sweep.

- **`setup`: rejoined an orphaned clause in the never-writes boundary.** The sentence ended with a
  period and then continued lowercase ("...settings surface. the printed edit is the operator's to
  apply."). The `context-usage` sibling carries the identical slot joined with a semicolon, and this
  one now matches it. Whole-repo extract-ssot sweep.

## [0.7.17]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.7.16]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.7.15]

### Changed

- **`statusline-tee.sh` names its bash-version and settings-read logic.** Repeated inline
  `BASH_VERSINFO` comparisons became a Bash-version helper (keeping each call site's own
  4.1/4.2 floor), the duplicated settings-JSON read became a settings-reading helper
  (non-caching, same reads), and an append uses `lines+=()`. Behavior is unchanged. Code-tidying
  sweep, behavior-preserving.

## [0.7.14]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Consumers`, below
  the section that already documents configuration. The generated table itself is unchanged; only
  its placement moved. Docs-hygiene sweep, L8-write-for-humans.

## [0.7.13]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.7.12]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** `bench/bench-load.sh`
  reads the sample files once into a variable feeding both aggregation passes (equivalence
  rests on the sole writer's `printf '%s\n'` newline termination, verified; empty-glob and
  blank-line cases proven identical), `bench/lib-bench.sh`'s median collapses its
  sorted-string plus manual re-read into `mapfile -t` (17-case differential corpus, zero
  diffs), and `scripts/statusline-tee.test.sh` drops a constant-false `sess-gate` disjunct
  (the id appears nowhere as an input; removal moves the DIFFERS cluster further from
  convergence). Suites green (13 + 96); cross-plugin drift gate green; live hook and
  statusline sources untouched.

## [0.7.11]

### Changed

- **Instruction-surface de-slop (#2891, guardrails cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.7.10]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.7.9]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.7.8]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.7.7]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.7.6]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.7.5]

### Added

- **Reader contract: cloud / remote degraded mode.** Documents that cloud and remote-session
  containers typically have no statusline producer and an ephemeral filesystem, so the tee path is
  absent by expectation and capability detection classifies **unknown → reactive-only**. Names the
  reactive signals a cloud consumer may use (own-session rate-limit errors, live sibling-automation
  429s, `stop-events.jsonl` when present), the orchestration thin-by-default fallback when headroom
  is unobservable, and the documented residual that a live cloud statusline/producer path is out of
  scope until one exists (#2697, #2736, #2747).

## [0.7.4]

### Added

- **bench:** commit the benchmark harness that produced #2521's render-path measurements
  (`bench/bench-idle.sh`, `bench/bench-load.sh`, `bench/trace-probe.sh`, `bench/lib-bench.sh`),
  adapted to run from a clean checkout against the repo's own tee, with `bench/README.md`
  recording the baseline numbers, platform, and spawn-floor method, and `bench/bench.test.sh`
  smoke-testing the harness in CI for behavior and output shape only, never timing (#2582).
  Review hardening over the scratch originals: fork-free timer reads (`printf -v`, no command
  substitution), a loud bash >= 5.0 refusal instead of an `EPOCHREALTIME` unbound-variable
  abort, render failures abort a lane instead of being timed, and the load lane's
  pad-to-one-second arithmetic no longer sleeps 0.1 s when a render took 0 ms.

## [0.7.3]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.7.2]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.7.1]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.7.0]

### Changed

- **The statusline refresh no longer writes the snapshot; it records to a spool and one
  elected refresh per 30 seconds flushes the batch.** Measured same-window here
  (Windows/MSYS, n=9): `render.sh` alone 234.4 ms, `render.sh` behind this wrapper
  1047.1 ms. The wrapper dominated, and the dominant term inside it was process
  creation, a cost MSYS has no cheap primitive for, on a path that fires on every
  assistant message AND every `refreshInterval` tick, once per open session. 0.6.x
  made that work cheaper (nine spawns to four); this release takes it off the render
  path instead. The common refresh now runs **zero external processes and zero
  subshells**, asserted by an `xtrace` of a non-elected render rather than by reading
  the code.

  What a refresh does now: extract `session_id` by parameter expansion, strip CR/LF
  (a JSON string cannot contain either, so this is lossless), stamp the epoch with
  `printf -v '%(%s)T'`, and overwrite the session's `spool/<session>.json` file in the
  plugin's runtime directory with one line. All builtins.

  **Per-session files, not a shared append spool.** POSIX specifies atomicity for
  concurrent writes to pipes up to `PIPE_BUF` and explicitly leaves regular-file
  behavior unspecified; through Cygwin/MSYS the observed no-interleave bound on
  appends is around a kilobyte while statusline payloads are multiple kilobytes, and
  bash's buffered builtin output can split one large record across syscalls anyway.
  Atomicity therefore comes from **file disjointness**, not from an argument about
  write sizes. No two writers ever share a file, and each record is one line written
  with a truncating `>`. A record torn by a kill mid-write fails `fromjson` in
  the drain and is dropped, which is covered by a test.

  **The filename is a shard key, never trusted data.** `session_id` arrives in the
  harness payload; it must match `^[A-Za-z0-9._-]{1,64}$` and not begin with a dot, or
  it shards to the literal name `misc`. Traversal attempts, embedded quotes,
  200-character values and JSON nulls are all covered.

  **Election is stamp-based, and the elected refresh drains in-process.** There is no
  timer to hang this on: Claude Code hooks are strictly event-driven and none fires on
  a schedule (<https://code.claude.com/docs/en/hooks.md>), an OS scheduler would mean
  three mechanisms across three platforms, and a resident lock-holder would have to be
  forked off a render, the exact cost being removed, and would be killed with it,
  since Claude Code cancels in-flight statusline scripts. So the renders are the clock:
  whichever finds `spool/.last-drain` older than the cadence takes `spool/.drain.lock`,
  re-reads the stamp under it (a herd collapses for one failed `mkdir`), and flushes.
  The drain uses its OWN lock rather than the snapshot lock, so `tee_snapshot` keeps
  the concurrent-writer lock, the atomic temp-then-rename and the windowless-writer
  preservation check exactly as they were.

  **The snapshot body is byte-identical apart from `captured_at`**, proven by
  `diff <(jq -S 'del(.captured_at)' pristine) <(jq -S 'del(.captured_at)' patched)`.
  The body projection is now one shared jq function called by both the live probe and
  the drain, so the two cannot drift. `captured_at` is the **observation time of the
  chosen record**, never the flush time. That is what lets a windowless refresh
  flush a window-bearing sibling's record without faking freshness.

  **Reader-visible change, inside the existing contract:** the contract file now trails
  the newest refresh on the machine by up to 30 seconds instead of being rewritten on
  every refresh. The reader contract budgets ten minutes of staleness and its operable
  floor values are unchanged; `reference/reader-contract.md` documents the cadence,
  the `spool/` inventory and the `.tee-disabled` marker.

  **The enablement gate still gates the write**, but it cannot be evaluated on the
  render path, because reading settings costs a `jq`. A drain that reads
  `rate_limits_enabled: false` writes an epoch-stamped `.tee-disabled` marker and
  drops the spool; refreshes then stop recording on one builtin test. The marker
  expires, so a re-enabled plugin recovers on its own without a restart.

  Bash 4.2 is the floor (`%(%s)T` is a 4.2 builtin). Below it, on macOS bash 3.2 where
  `fork` is cheap and this problem does not arise, the previous synchronous path runs
  untouched, and the tee's async switch variable set to 1 keeps its current behavior on every version.

  All 75 pre-existing assertions pass unmodified; the suite is now 96.

## [0.6.3]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.6.2]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.6.1]

### Changed

- Cut statusline tee from 9 process spawns to 4.

- **The settings document reaches `jq` through the environment, not through argv
  and not through a temp file.** A settings file can hold credentials, and argv is
  world-readable via `ps`/`/proc/<pid>/cmdline` for the life of the process while
  `/proc/<pid>/environ` is owner-only. Both readers now bind `$doc` from
  the tee's settings-document environment variable through one shared prelude, so neither can drift back:
  the tee's settings-option reader, which the managed scope calls on every refresh wherever a
  `managed-settings.json` exists, and the tee's probe.

  This also restores the fail-OPEN behavior on a malformed settings file. Parsing
  the document jq-side (`--argjson`, `--slurpfile`) aborts the whole invocation
  before the filter runs, which took the snapshot down with the verdict; parsing it
  filter-side under `try` yields an empty verdict and leaves the snapshot alone.
  And it keeps the read off any jq-opened path: a native jq on Windows cannot open
  an MSYS-style path, and `$TMPDIR` under MSYS is one.

  Net spawns: measured against the slurpfile form on the same machine, a
  steady-state refresh drops two external commands (`mktemp` and `rm`, which that
  form added) and one subshell: 7 distinct `BASHPID`s to 6. The externals that
  remain are the ones 0.6.0 documented as the contract itself.

## [0.6.0]

### Changed

- **The statusline tee cost ~450 ms of process spawns on every refresh; it now costs ~180 ms,
  with no change to what it writes.** This script runs once per assistant message AND once per
  `refreshInterval` tick, in every open session, so its cost is multiplied by how many sessions
  the user keeps open. At ten sessions on `refreshInterval: 1` it was the dominant term in
  statusline latency. Nothing about the snapshot changed: the contract file's body is
  byte-identical, and the 71 pre-existing assertions pass unmodified.

  Per refresh, external commands went from nine to four and subshell forks from eleven to six.
  The four that remain are the contract itself and are deliberately untouched: one `jq` to build
  the snapshot, `mkdir`/`rmdir` for the concurrent-writer lock, and `mv` for the atomic rename.
  What went:

  - **Three `jq` spawns became one.** A new probe helper produces the snapshot body, the
    window-bearing verdict and the user-scope enablement verdict in a single pass. The settings
    document is read by bash (`$(<file)`, which bash performs without forking) and handed over as
    `--argjson`, never opened by jq, preserving the existing reason the read was a shell
    redirection: a native jq on Windows cannot open an MSYS-style path. The verdict filter is now
    a single constant shared by the probe and the settings-option reader, so the two cannot drift.
  - **The tee's enabled check consumes the probed verdict**, with a fallback to its own read when no
    probe has run, so a direct call to it (no `main`) behaves exactly as before. The gate moved
    next to the write it governs, which is the only thing it decides.
  - **`uname` is no longer spawned to discover that no managed-settings file exists.**
    The managed-settings file lister now tests all three candidate locations with builtins first;
    the platform table still decides whenever one is actually present.
  - **`date -u` became `TZ=UTC printf -v … '%(…)T'`**, a bash builtin, output verified identical.
  - **`mkdir -p` and `chmod 700` on the contract directory run only when it is absent.**
    Both were unconditional, and both are processes re-asserting a state that already held.

  One deliberate behavioral tradeoff, called out because it is a real one: the contract
  directory's owner-only mode is now asserted at creation instead of re-asserted on every refresh,
  so a mode that a user or another tool later loosens is no longer silently corrected. No builtin
  can read a file mode, so the alternative is a `stat` process per refresh, exactly the cost being
  removed.

### Added

- **The tee's async switch variable, set to 1, detaches the snapshot from the render. Off by default, and the measurements
  say why.** The snapshot is a side effect. Nothing the wrapped command prints depends on it, and
  the reader contract budgets ten minutes of staleness, so it is a natural candidate for running
  out of line. It skips no work: every refresh still takes the lock and writes.

  Detaching is a clear win for one session and a clear loss for many. MSYS has no native `fork()`,
  so forking a bash subshell holding the payload was measured at 75–200 ms against ~24 ms to exec
  a small binary. Detaching does not make the work cheaper; it buys back the render's critical path
  by paying a fork more expensive than the execs it steps around, and it lets successive refreshes
  overlap instead of serialize. Measured (Windows, 24 cores, statusline + tee):

  |                                   | sync (default) | async      |
  | --------------------------------- | -------------- | ---------- |
  | one session, refreshes 1 s apart  | 660 ms         | **222 ms** |
  | ten sessions at 1 Hz, median      | **2265 ms**    | 4476 ms    |
  | ten sessions, peak bash processes | **50**         | 71         |

  Sessions, not refresh rate, is the variable that decides. Turn it on if you run one or two
  windows; leave it off if you run many. The durable fix removes the cost instead of moving it:
  the render appends its payload to a spool file with zero forks, drained by one periodic
  writer. That is not this flag.

  When enabled, detachment is threefold and every part is required: stdout and stderr go to
  `/dev/null` (otherwise the child holds the statusline pipe open and Claude Code waits for EOF
  long after the render finished, cancelling out the point), stdin is closed, and the job is
  disowned. A cancelled refresh can now be killed mid-write, which is the case the existing
  temp-file-plus-rename, reclaim traps and age-filtered sweep were already built for.

- **Four assertions covering the detached path** (75 total, up from 71): stdout carries only the
  wrapped command's output, the snapshot still lands, it carries the session's windows, and a
  reader consuming stdout to EOF is not made to wait on the child. The suite runs the default
  synchronous path everywhere else, so assertions that a snapshot was *not* written keep their
  meaning instead of passing vacuously against a race.

## [0.5.10]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.5.9]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.5.8]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN, with one
  visible skip notice per session and then exit 0. That is the correct posture for every hook in
  this plugin, so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

## [0.5.7]

### Fixed

- **The statusline tee's kill switch read only one of the three scopes the contract names, so a
  managed policy was silently ignored.** `0.5.6` moved the gate onto a direct settings read but
  implemented the user settings file alone. This repository's own
  `hook-config-delivery` convention, fact 5,
  states that `pluginConfigs` is read back from **user settings, the `--settings` flag, and managed
  settings**, so an organization that set `rate_limits_enabled: false` in
  `managed-settings.json` had the tee keep writing anyway. Managed settings are the
  highest-precedence scope and cannot be overridden by any user or project scope, which is exactly
  what makes that a policy bypass rather than a cosmetic omission.

  The gate now reads managed settings too, mirroring the channel-F exemplars the convention points
  at, `plugins/disk-hygiene/lib/killswitch_config.py` and the sibling bash reader
  `plugins/autonomy/hooks/lane-stop-gate-lib.sh`: the fixed per-platform root-owned paths
  (`/Library/Application Support/ClaudeCode/`, `/etc/claude-code/`, `C:/Program Files/ClaudeCode/`)
  selected by `uname -s`, plus the `managed-settings.d/` drop-ins in sorted order with later files
  overriding earlier ones. The Windows path is the literal absolute path the docs give, never
  `%ProgramFiles%`-derived, and every resolved path is re-checked as absolute. An
  environment-derived or relative base would let a repository redirect the one scope that outranks
  every other.

  **Precedence is now managed → user settings → environment**, highest first. Managed wins because
  a gate a user or a repository can out-vote is not a policy control. The environment channel also
  moved *below* user settings, which is a second behavior change and deliberate: it is retained
  only in case `CLAUDE_PLUGIN_OPTION_RATE_LIMITS_ENABLED` is ever delivered to a `statusLine`
  process, and for an unconfigured key a repository `.claude/settings.json` `env` block populates it
  freely with no provenance (same convention, fact 4), so it must not out-vote a value a real
  settings scope configured. Every previously held property survives: the tee fails **open** on a
  missing file, missing `jq`, malformed JSON, or an unrecognized platform; the `pluginConfigs` key
  is still matched by prefix so a fork or private catalog works; and the jq filter still avoids
  `// empty` on the value, using `tostring` plus an explicit `length == 0` emptiness test instead.
  The alternative operator treats `false` as falsy and would discard the exact value this gate
  exists to detect.

  **Residuals (accepted, unchanged by this release).** The *user* settings file is still located
  from `${CLAUDE_CONFIG_DIR:-$HOME/.claude}` rather than channel F's install-cache anchor, so a
  repository `env` block that redirects `CLAUDE_CONFIG_DIR` can still hide a user-scope `false`;
  and a value supplied only through a session `--settings` file is invisible to any on-disk read
  (channel F's own documented residual). Neither reaches the managed verdict, which is
  environment-independent by construction, so the scope an organization actually enforces with is
  now sound.

- **Nothing tested the gate at all.** `scripts/statusline-tee.test.sh` had no coverage of
  the tee's enabled check under either implementation; the `0.5.5` version passed review only because
  the tests injected the environment variable by hand, and `0.5.6` carried the same gap forward.
  The suite now drives the gate through real settings files on a scoped `HOME`: unconfigured (no
  file, and a file with no `pluginConfigs`), user `false` and user `true`, a `false` under a
  different marketplace suffix (the prefix match), another plugin's identically-named option and a
  prefix-colliding plugin name, malformed JSON and a missing `jq` (both fail open), and managed
  `false` over user `true` *and* managed `true` over user `false`. The mirror case is what
  distinguishes real precedence from an or-of-falses. Every case also asserts that the wrapped
  statusline's stdout is unchanged, because a gate that blanked the status line would be worse than
  the bug it closes; one unstubbed end-to-end case exercises the script exactly as `settings.json`
  invokes it.

  Managed settings live at fixed root-owned paths a test cannot write, so those cases source the
  wrapper and stub the path list. To make that possible the script gained a `main` function behind
  the `[[ "${BASH_SOURCE[0]}" == "${0}" ]]` sourcing guard already used elsewhere in this
  repository, and its stdin read moved inside it; a direct invocation behaves exactly as before.

- **The plugin's own documentation still described the pre-`0.5.5` single-surface switch.** Both
  the manifest's option `description` (which is what `/plugin configure` shows) and the README's
  `## Configuration` section called `rate_limits_enabled` the kill switch for the StopFailure
  hook alone, and the README additionally told operators that "disabling the statusline tee is the
  operator's edit", true before `0.5.5` gated the tee's write on the same option, wrong since.
  Both now say the switch governs the hook **and** the tee's snapshot write, and the README states
  where each surface reads it from and that the tee's precedence is managed → user → environment,
  so an operator can tell why a managed value outranks the one they set themselves.

## [0.5.6]

### Fixed

- **The statusline tee's kill switch read a channel that never reaches it.** The previous
  release gated the tee on `CLAUDE_PLUGIN_OPTION_RATE_LIMITS_ENABLED`, but Claude Code
  exports `CLAUDE_PLUGIN_OPTION_<KEY>` to **hook processes** only, and this script is invoked by
  absolute path from the user's `statusLine` setting. The variable was therefore always unset,
  the `:-true` fallback always won, and the gate was decorative -- it only appeared to work
  because the tests injected the variable by hand. The tee now reads
  `pluginConfigs.<plugin>@<marketplace>.options.rate_limits_enabled` from the user's
  settings directly, the sanctioned route for a non-hook consumer. The `pluginConfigs` key is
  matched by prefix so a fork or private catalog works, and every failure path -- no settings
  file, no jq, malformed JSON -- still runs the tee.

## [0.5.5]

### Fixed

- **The statusline tee ignored `rate_limits_enabled` and wrote on every render regardless.**
  `scripts/statusline-tee.sh` is invoked by absolute path from the user's `settings.json`
  `statusLine`, not by the plugin hook runner, so it was reached whatever the plugin's enablement
  said. It was the one code path in this plugin that kept running while the plugin was disabled,
  rewriting `~/.claude/rate-limits/rate-limits.json` on the statusline's refresh cadence. It
  now consults the option before taking the snapshot.

  The gate uses the new `hook::is_enabled` predicate rather than `hook::check_enabled`. The tee is
  a **transparent wrapper** around the user's real statusline: `check_enabled` exits 0, which here
  would have suppressed the wrapped command's stdout and blanked the status line. Only the tee's
  own write is skipped; the passthrough is unconditional and byte-identical either way. If the
  shared library cannot be read the tee still runs, consistent with this script's existing rule
  that no tee outcome ever alters the wrapped statusline.

## [0.5.4]

### Fixed

- **A cited plugins-reference section had been renamed upstream.** `scripts/statusline-shim.sh`
  attributed the 14-day orphaned-cache-directory grace period to a section called "Plugin cache and
  file access". That section is now titled **"Plugin caching and file resolution"**, and the cache
  root it documents is `~/.claude/plugins/cache`. The behavior cited is unchanged and still stated
  verbatim; only the section title a reader would search for had moved, which is exactly the kind of
  silent rot that makes a citation unfollowable. The comment now names the current title and records
  the former one so the rename is traceable.

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `hooks/record-rate-limit-stop.sh`: `StopFailure` still carries `Can block?: No` with
    "Output and exit code are ignored", which is what makes the hook side-effect-only.
  - `scripts/statusline-shim.sh`: the 14-day orphaned-version-directory grace period, quoted
    verbatim from the plugins reference.
  - `reference/reader-contract.md`: `used_percentage` running 0 to 100, `resets_at` in Unix
    epoch seconds, and `rate_limits` appearing only for Claude.ai subscribers with each window
    independently absent (statusline reference).

## [0.5.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.5.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token
  the payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.5.2]

### Fixed

- **Shared `hook-utils.sh`: `env -S` / `--split-string` no longer hides a whole command from the
  git guards (#2124).** `-S` exists so a shebang line can pass OPTIONS to env
  (`#!/usr/bin/env -S -i prog`), so the words it splits out are env's own arguments. The resolver
  spliced them back into the scan but resumed at the COMMAND dispatcher, which read a leading
  option in the split string as the command NAME and gave up. `env -S '-C <dir> git push --force'`
  resolved to no git at all, so every guard built on `hook::git_resolve_index` skipped the command
  unexamined. Parsing now resumes inside env's own option loop. That also keeps env's single chdir
  slot last-wins across the splice, so `env -C a -S '-C b git …'` reports `b`, matching GNU env.
  Synced from `lib/hook-utils.sh`.

## [0.5.1]

### Fixed

- **Shared `hook-utils.sh`: a NUL byte inside a payload value no longer makes `hook::jq_fields`
  come back empty (#2120).** The helper delimits its batched fields with NUL, and a JSON string may
  legitimately encode one: a `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
  byte, the read split that value in two, the cardinality check saw one value too many, and the
  helper returned non-zero, which every caller treats as "skip", so the hook exited without doing
  its work. Each value is now NUL-stripped INSIDE the jq filter, so the delimiter provably cannot
  occur in a value. Stripping is not a lesser alternative to an encoding scheme, it is the only
  representable behavior: a bash variable cannot hold a NUL byte, and the per-field command
  substitution this helper replaced dropped the byte and kept the rest of the value, so content
  AFTER a NUL is returned and scanned exactly as it was before the batching. Synced from
  `lib/hook-utils.sh`.

## [0.5.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.4.4]

### Added

- **Reader contract: an operable read cadence for the reactive-only detection records.** The
  contract told consumers to "react to the detection records" with no when and no recency bound,
  the one thing a lane agent cannot derive. It now specifies: read on entering reactive-only and
  again before each new work claim; the recency baseline starts at the consumer's own start time
  and advances with each resume attempt (per-consumer, in-memory, never persisted). Records newer
  than it are live signal, older ones are history that never justifies a new pause on its own. The
  two inlined floors in `prompts/loops/loop-lane-prompts.md` are updated in the same change.

## [0.4.3]

### Fixed

- **The shim no longer runs an uninstalled plugin's tee (#1849).** `claude plugin uninstall` does
  not delete the version directory: the plugins reference documents that updating or uninstalling
  marks the previous version directory orphaned and removes it automatically 14 days later, so the
  files, `scripts/statusline-tee.sh` included, stay on disk for that whole window. `resolve_tee()`
  matched on the glob and mtime alone, so a removed plugin kept teeing and kept writing snapshots
  with no signal to the operator. A candidate whose version directory carries the orphan marker is
  now skipped, so uninstalling stops the tee at the next statusline refresh. The marking is
  documented; the marker's on-disk spelling was measured (Claude Code 2.1.220, against a relocated
  `CLAUDE_CONFIG_DIR`) and the shim's header records both, along with the fallback: should upstream
  rename or drop the marker, resolution degrades to exactly what it does today: a stale tee, never
  a broken statusline. The undocumented `installed_plugins.json` the header previously rejected
  stays rejected. Port of the context-usage fix from #1787 / PR #1844; the two shims remain
  deliberately unregistered as a byte-identical cluster (plugin name and header prose differ).

  **Existing installs need one `apply`.** The statusline runs the durable copy at
  `bin/statusline-shim.sh` in the plugin's runtime directory, which a plugin update never overwrites, so
  an operator who ran `apply` before this release keeps running the old shim, and keeps selecting
  orphaned tees, until they re-run it. `setup check` previously reported any installed-vs-shipped
  difference as INFO on the premise that an older revision "still resolves the newest tee"; that
  premise is what this fix falsifies, so a copy below revision 3 is now a FAIL with the migration
  stated in the finding. Uninstalling first is the trap worth naming: the setup skill goes with the
  plugin while the stale shim stays behind, leaving no in-product path to the remediation.

## [0.4.2]

### Changed

- **`setup`'s shell-wrapped statusline step now verifies its escaping by running a command instead
  of asking for a mental round-trip.** The check is `printf '%s\n' '<escaped original command>'`,
  compared against the original. Its single-quoted argument reproduces exactly the quoting context
  the emitted `sh -c '<escaped>'` uses; a double-quoted wrapper would instead let the outer shell
  expand any `$(...)` or backticks in the operator's own command before the check ever ran. Applied
  in step with `context-usage`'s near-identical setup skill.

## [0.4.1]

### Changed

- **Shared `hook-utils.sh`: a hook invocation spawns three fewer external processes (#1978).**
  Every hook that buffers its stdin paid an `awk` (one float division, to slice the read timeout), a
  `printf | tr -d '\r'` pipeline (a fork and an exec to delete one byte class from a string bash
  rewrites in place), and a `jq -e .` validity probe over a buffer the read loop had already parsed
  with jq. On Windows Git Bash, where process creation is `fork()` emulation, each spawn costs
  ~140 ms. Behavior is unchanged: the slice keeps the three-decimal form `read -t` is given, the
  buffer is CR-stripped as before, and the completeness verdict is reused only when jq itself
  produced it, so a host without jq still fails open exactly as it did. Also adds
  `hook::jq_fields`, which extracts several fields from one payload in a single jq process for
  hooks that read two or three of them. Synced from `lib/hook-utils.sh`.

## [0.4.0]

### Fixed

- **The statusline tee no longer leaks its atomic-write temp file when the harness cancels it
  (#1807).** Claude Code
  [cancels an in-flight statusline script](https://code.claude.com/docs/en/statusline) when a new
  update arrives while the previous one is still running, and a cancellation between the write and
  the rename left the temp file behind permanently. No failed `rm` was needed to explain it. The
  process simply never reached the reclaim line. The only reclaim paths were write-failure and
  retry-exhaustion. 61 orphans were found clustered in one busy 27-hour window, which is the shape
  the correlation predicts: the rename retry loop holds the file open longest exactly when the
  target is contended, which is also when the session is busy enough to trigger a cancelling update.

  Two mechanisms ship, because neither is sufficient alone. A trap reclaims on exit and on a
  catch-able signal; an age-filtered sweep of leftover siblings on the next refresh recovers what a
  SIGKILL, a crash, or power loss leaves, which no trap can. Reproduced with an `mv` shim that parks
  so the kill lands inside the window: **before**, SIGTERM and SIGKILL each leak one file;
  **after**, SIGTERM leaks none and a SIGKILL orphan is reclaimed by the next refresh.

  The sweep costs nothing on a clean directory. A shell glob decides whether to spawn anything at
  all, so a normal refresh runs no extra process on a path that already sits at two to four times
  the 300 ms debounce interval. Its one-minute age floor cannot race a concurrent session's live
  temp, whose write-to-rename window is sub-second and bounded by the 300 ms retry loop.

- **A session with no rate-limit windows no longer overwrites a snapshot that has them (#1807).**
  On a mixed-auth machine an API-key or enterprise session would land a snapshot with `rate_limits`
  absent and a **fresh** `captured_at`, so consumers never saw "stale". They saw a current snapshot
  with no data and dropped to whole-guard reactive-only, on a machine where a window-bearing session
  had good data available. Each such landing could destroy up to the reader contract's full
  ten-minute staleness budget of usable proactive data.

  The tee now skips the write when this session has no `rate_limits` and the target already has
  them. Window-bearing is decided structurally (jq `has("rate_limits")`, on the payload and on the
  target), never by substring, which a forwarded value merely containing the string
  `"rate_limits"` (e.g. a session name) would defeat and clobber real windows. The preservation
  decision is serialized with the rename through a `mkdir`-based writer lock (atomic everywhere
  this runs, including Git Bash where `flock` is unavailable; a lock left by a killed writer is
  stolen past the same one-minute age floor the temp sweep uses), because an unserialized
  check-then-write let a windowless writer pass its check, lose the CPU to a window-bearing
  writer's rename, and clobber the fresh windows anyway. On lock-acquisition failure the
  windowless writer skips its write and the window-bearing writer proceeds unlocked.
  Last-writer-wins between window-bearing snapshots is the pre-existing contract. The orphan sweep
  runs before the preservation early-return, so a machine where only windowless sessions remain
  active still reclaims a killed session's temp file. A windowless session still writes when the
  target has no windows either, so a machine with no window-bearing session keeps an honest
  staleness signal rather than an empty directory.

### Changed

- **`reference/reader-contract.md` inventories the temp-file shape.** The directory listing named
  `stop-events.jsonl.lock` and explicitly told tooling sweeping the directory to expect it, while
  omitting the only litter actually found there. It now documents
  `.rate-limits.json.tmp.<pid>.<random>`, why it can outlive its writer, and that a cleanup tool
  should leave it alone. One may belong to a live concurrent session, and the tee reclaims them
  itself. The script header's atomicity comment says the same, rather than implying the rename is
  the only outcome.

## [0.3.8]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, its files are still accepted. That case is a `mktemp -d` fixture
  checkout, which is how this repository's own hook suites run. Temp roots come from `TMPDIR` /
  `TMP` / `TEMP` plus the
  POSIX defaults, canonicalized through the same pipeline the membership comparison already uses.
  Synced from `lib/hook-utils.sh`.

## [0.3.7]

### Fixed

- **Shared `hook-utils.sh`: a wrapper's working-directory change is no longer lost when a caller
  parses only git's own global options (#1503).** `hook::git_resolve_index` walks wrapper programs
  (`env`, `sudo`, …) to reach the real `git` token, and a caller that scopes its git-global parsing
  to the slice starting at that token cannot see a relocation the wrapper already performed. GNU env
  documents `-C, --chdir=DIR` as "change working directory to DIR". The resolver now reports those
  directories in a new `HOOK_GIT_RESOLVED_WRAPPER_DIRS` result global, in execution order, so a
  caller composes them ahead of git's own globals instead of dropping them. Five spellings are read
  (`-C DIR`, `-CDIR`, `--chdir DIR`, `--chdir=DIR`, and a clustered `-vC DIR`), a repeat within one
  `env` is last-wins as env itself resolves it, and sudo's `-D`/`--chdir` is read in its unclustered
  spellings. A chdir spelled inside `-S`/`--split-string` is NOT read; that path already fails open
  for any command on `main` and is tracked in #1814. This plugin does not consume the new global; the sync keeps its copy
  byte-identical with the source. Synced from `lib/hook-utils.sh`.

## [0.3.6]

### Fixed

- **Shared `hook-utils.sh`: an in-project file spelled as a Windows 8.3 short name is no longer
  silently skipped by the shared membership guard (#1636).** `hook::physical_path` canonicalized
  with GNU realpath, which under Git Bash resolves symlinks but leaves 8.3 short names
  (`KYLESE~1`) unexpanded, so a short-form `file_path` failed the `CLAUDE_PROJECT_DIR` prefix
  comparison in `hook::read_file_path`. The lib now expands short names on Windows/MSYS hosts
  (new `hook::expand_8dot3`, via `cygpath -l`) before the comparison, and only when the expanded
  form actually differs; a genuinely out-of-project file is still skipped. 8.3 generation is a
  per-volume property (`fsutil 8dot3name query`), so the defect was live only for checkouts on a
  volume that generates short names. Synced from `lib/hook-utils.sh`; this plugin's own hooks do
  not consume the membership guard, so their behavior is unchanged.

## [0.3.5]

### Fixed

- **The tee's `account` forward-pass no longer promises a no-change upgrade path it cannot deliver
  (#1685).** Four surfaces claimed that the release adding an account identifier upgrades the tee
  file for free: the reader contract's tee-shape bullet and single-account gap invariant, the
  README's known-gap bullet ("the wrapper automatically adopts any future account-identifying field
  the schema grows"), and the tee script's own header comment. Each described the writer accurately
  and then drew a conclusion broader than it supports. The writer selects on the **top-level key
  name only** (`to_entries` over the root object), matching `account` as a **case-insensitive
  substring**; an unmatched key is dropped with no diagnostic, in a contract that fail-closes on
  every other unresolvable input. The promise therefore holds only when the new field's own
  top-level key name contains `account`: `user`, `identity`, `org`, `seat`, and an `account_uuid`
  buried inside a non-matching object all vanish silently. All four surfaces now scope the claim to
  that shape and say every other shape needs a writer change.
- **The reader contract now states that a forward-passed key carries its whole value.** A selected
  top-level key crosses complete, nested objects included (`account_info: {uuid, display_name}`), so
  the untrusted-value discipline is restated to cover an **object of arbitrary strings** rather than
  only a scalar. The parse-with-a-JSON-parser, never-interpolate rule applies to the whole subtree.
- `statusline-tee.sh`'s **behavior is unchanged**; only its header comment was corrected. Widening
  the filter is a design question owned by `TODO(#1218)`, not this correction.

## [0.3.4]

### Fixed

- **Reader contract: the capability-detection mode table no longer contradicts its own per-window
  prose (#1612).** The table collapsed "tee file absent, stale, missing `rate_limits`, or absurd
  values" into one whole-guard `unknown → reactive-only` row, while the prose four lines below scoped
  an absurd value to "that window". The table is the line consumers copied, so the stricter reading
  won in practice: a single garbage window dropped the entire guard to reactive-only even with a valid
  window sitting at or above the 90% pause threshold. The guard failed open in exactly the case where
  it still had trustworthy data to pause on. The table now carries a **Scope** column and splits that
  row: tee file absent, stale, or missing `rate_limits` stay whole-guard; an absurd `used_percentage`
  or `resets_at` makes only that window unknown; and a separate whole-guard row states that
  reactive-only is reached only when no window is plausible. The prose adds the operative consequence
  the contract had left implicit: keep applying the floor to every still-plausible window, one absurd
  window is no reason to ignore a valid window already at or above 90, and a trip on the only
  plausible window is still a trip. The operable floor's values are unchanged.

## [0.3.3]

### Fixed

- **Shared `hook-utils.sh`: a large tool payload no longer makes this plugin's hooks silently
  skip (#1563).** `hook::buffer_stdin` read the hook payload with `read -d ''`, which consumes a
  pipe one byte at a time (~32 KB/s on Git Bash), so the `stdin_read_timeout` bound was really a
  ~64 KB throughput ceiling rather than the stall detector it was written to be. Past that ceiling
  the read returned a truncated payload and rc 1, and this plugin's hooks took their `|| exit 0`
  branch. The hook did not run at all, with no diagnostic, on exactly the large writes it was
  most wanted for. The read is now chunked (`read -N`), which bash satisfies with block reads, and
  the bound became a true idle bound: `read -t` is a deadline for the whole requested read rather
  than an inactivity timer, so a timed-out read that nevertheless returned bytes is now treated as
  progress. Its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`; this plugin's own hook behavior is otherwise unchanged.

## [0.3.2]

### Fixed

- **Shared `hook-utils.sh`: a bare or trailing unquoted `NAME=value` Bash
  command no longer leaks the assignment value into the privacy-safe
  telemetry/audit subject.** `hook::extract_bash_subject` stripped a leading
  `VAR=value` prefix only when a following command word consumed it, so a
  command whose LAST token was an unquoted assignment (e.g. `TOKEN=ghp_…`)
  survived to the subject and emitted `Bash:TOKEN=ghp_…` into
  `hook-events.jsonl` and any wired `HOOK_TELEMETRY_SINK`. A resolved token
  still shaped like a shell assignment now bails to the bare `Bash` subject,
  matching the existing quoted-value bail (`VAR=x cmd` still reduces to
  `Bash:cmd`). Synced from `lib/hook-utils.sh`; the subject is
  telemetry/audit-only, so no hook block/allow behavior changes.

## [0.3.1]

### Fixed

- **Setup's headless reconfigure recipe no longer claims `-y` is CLI-required for a non-TTY
  `uninstall`.** Verified against the live CLI (2.1.220) and current docs: `-y` only skips
  `uninstall`'s `--prune` confirmation, and this recipe never passes `--prune`, so `-y` had no
  effect and is no longer part of the recipe (#1410).

## [0.3.0]

### Added

- `scripts/statusline-shim.sh`: the durable statusline wiring target. The operator wires the shim
  once; it resolves the newest installed `statusline-tee.sh` at run time (newest by mtime across
  marketplaces under the effective `${CLAUDE_CONFIG_DIR:-~/.claude}` config root, skipping
  transient `temp_*` cache clones), so plugin version bumps never require re-wiring. Transparent
  in every path: no tee installed degrades to running the wrapped statusline alone, and a
  wired-standalone shim prints one diagnostic line instead of leaving a blank bar.
  Pure Bash builtins, with no subprocess on the statusline path. Black-box test harness with 31
  assertions, including the two-shim chaining case and a relocated `CLAUDE_CONFIG_DIR`.
- **A setup action that installs the shim**: the skill is no longer check-only. It installs the shim (byte-identical
  copy to `bin/statusline-shim.sh` in the plugin's runtime directory, idempotent, inert until the operator
  wires it) and writes nothing else; `settings.json` stays the operator's to edit.

### Changed

- **Wiring is now the shim, not the tee** (breaking for the printed wiring only; existing wiring
  keeps working until the next update). `setup check` prints
  `bash <runtime directory>/bin/statusline-shim.sh …`, gained an installed-shim state check,
  and reclassifies a statusline wired to a version-pinned plugin-cache path as LEGACY wiring
  regardless of whether that file currently exists. The old state only flagged a missing file.
  Rationale: `${CLAUDE_PLUGIN_ROOT}` is version-pinned and the old version directory is pruned
  ~14 days after an update, so cache-path wiring stops teeing at the next bump and then breaks the
  operator's whole statusline (`bash <missing>` → 127).
- `setup check` prints the sibling-composition wiring when `context-usage` is also installed, and
  states the measured per-tee refresh cost (~0.6–0.9 s on Windows/Git Bash, spawn-bound).
- `setup check` **unwraps recognized guard shims before composing the wiring it prints**, so a
  statusline already wired through the sibling shim (or through this one) is not wrapped a
  second time. Re-wrapping produced a chain running one tee twice, a duplicated write and
  another 0.6–0.9 s on every refresh, whenever the plugins were configured in sequence or
  `check` was simply re-run.
- The **combined sibling wiring is gated on the sibling shim actually existing**. `context-usage`
  being installed is not enough: its shim is written by its own `setup apply`, and printing a
  command that names a missing file reintroduces the `bash <missing>` → 127 failure this whole
  change exists to remove. When the shim is absent the single-shim form is printed instead,
  with the sibling's `apply` named as the step that unlocks the combined form.
- **Uninstall guidance is now ordered**: unwrap `statusLine` FIRST, then remove
  `~/.claude/rate-limits/`. The previous "either order" wording let an operator delete the shim
  while the wiring still named it, which is the 127 failure again. The shim's own fallback
  cannot cover it, because the fallback lives in the deleted file.

## [0.2.1]

### Changed

- **Setup states the accurate reason it is check-only.** It claimed the check-only carve-out as
  scoped to plugins whose entire configuration is native `userConfig`, a premise this plugin does
  not meet, since its statusline wiring lives in the user's own `settings.json`. The conclusion was
  right and the justification was not. The Purpose now names the condition that actually holds: no
  writable owned artifact anywhere in the surface. Each of the three surfaces is enumerated with why
  setup cannot write it, and the machine files under `~/.claude/rate-limits/` are called out as
  runtime-owned plugin data rather than a fourth, operator-editable surface, which is what
  distinguishes a plugin that must not invent an `apply` from one that owes a narrow one.
- **Setup documents the headless reconfiguration route beside the interactive one.** The kill
  switch's only route was `/plugin configure rate-limits`, leaving a headless consumer with
  nothing; the obvious guess, re-running `claude plugin install --config`, silently no-ops on an
  installed plugin. The fresh-install-only behavior and the uninstall-then-reinstall route it forces
  are now stated where the reconfiguration guidance lives. The recipe passes `-s <scope>` on both
  halves and `-y` on the uninstall: both commands default to `-s user`, so an unscoped pair removes a
  separate user record while a project- or local-scoped install keeps loading, and a non-TTY
  uninstall requires the confirmation flag to run at all.
- **The reader contract no longer cites a repository-level document.** Its no-`experimental.monitors`
  note pointed at `docs/PLUGIN-PHILOSOPHY.md`, a path that does not exist in an installed plugin's
  cache. Where this contract is read by sibling-plugin consumers, the citation resolves to nothing.
  The note now states the reason a reader needs (Monitors is experimental; this plugin takes no
  dependency on one until it stabilizes) without a pointer that cannot be followed.

## [0.2.0]

### Changed

- **The single-account-per-machine text is repointed at its owner.** This reader contract
  carried its own copy of the assumption while naming loop-lane §6 as its owner, so the copy would
  contradict §6 the moment §6 moved, which it now has: §6 reframes the assumption as a known gap.
  §6 owns the framing; what stays here cites it rather than asserting it independently. What is
  local to the guard stays local: the writer already
  forward-passes any top-level `account`-matching key, so an identity field costs no plugin change
  the release one appears. The account-identity design itself is `TODO(#1218)`.

## [0.1.0]

### Added

- **Statusline tee wrapper** (`scripts/statusline-tee.sh`): transparent passthrough around the
  user's statusline command that atomically tees `rate_limits`, `captured_at`, and every
  session-distinguishing stdin field to the fixed contract path
  `~/.claude/rate-limits/rate-limits.json` (temp file + rename; Windows locked-target renames
  retried then skipped without ever affecting the statusline pipeline). Standalone minimal
  statusline when invoked with no wrapped command; visible notice instead of a silent skip when
  `jq` is absent.
- **StopFailure detection hook** (`hooks/record-rate-limit-stop.sh`, matcher `rate_limit`):
  side-effect-only, jq-free reactive fallback appending bounded JSONL detection records to
  `~/.claude/rate-limits/stop-events.jsonl`. Kill switch via the `rate_limits_enabled`
  `userConfig` boolean.
- **Reader contract** (`reference/reader-contract.md`): the operable floor consumers inline, namely
  the fixed tee path, 90%-of-either-window pause threshold, tripped-window `resets_at` pause end
  (later `resets_at` only when both windows trip), 10-minute staleness rule with mandatory
  session-Monitor arming while paused, capability-detect fail-open (absent/absurd values →
  reactive-only), and drain-then-pause.
- **Check-only `setup` skill**: verifies `jq`, tee freshness (distinguishing "no statusline
  configured" from "wrapper missing" and from a cache path gone stale after a plugin update), and
  the hook kill switch; prints the exact `settings.json` statusline edit for the operator. The
  skill never mutates user settings.
