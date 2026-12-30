# Changelog

All notable changes to the `eol-normalizer` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.1.20] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [2.1.19] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [2.1.18] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/plugin-reconfiguration.md`.

## [2.1.17] - 2026-12-25

### Changed

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [2.1.16] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- A file that already has CRLF line endings is no longer rewritten under an `eol=crlf` rule, and on machines without Perl a carriage return inside a line is kept when a file is converted to LF.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [2.1.15] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.1.14] - 2026-12-23

### Changed

- `/eol-normalizer:setup` cites the hook file that states the Bash 3.2 floor.

## [2.1.13] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

## [2.1.12] - 2026-12-23

### Changed

- `/eol-normalizer:setup check` reports `eol_normalizer_lint_gitignored`.

## [2.1.11] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.1.10] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.1.9] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.1.8] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [2.1.7] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [2.1.6] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [2.1.5] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [2.1.4] - 2026-12-14

### Fixed

- **The plugin description names the edit hook.** It said line endings are normalized once per
  batch of tool calls; the `PostToolUse` hook normalizes each file a `Write`, `Edit` or `MultiEdit`
  wrote. The hook's own description now names `MultiEdit` too.

## [2.1.3] - 2026-12-14

### Fixed

- **`setup apply`: the toggle line names both directions.** It said "toggle off: set
  `eol_normalizer_enabled` to `true`", which leaves the hook on. It now says to set it to `false` or
  `true` to turn the hook off or back on.
- **`setup check` describes the edit hook.** It said the hook runs once per batch of tool calls; it
  runs after each `Write`, `Edit` or `MultiEdit` and reads the written file's path with `jq`.

## [2.1.2] - 2026-12-12

### Changed

- A `Write`, `Edit` or `MultiEdit` of a file whose line endings already satisfy every `eol=` rule that could apply to it now costs one `node` launcher and nothing else: the launcher's new `--skip-unless-eol-work` gate reads the file and the repository's attribute and config files in-process and starts no bash, `jq` or `git`. A file that may need a rewrite, or anything the gate cannot read or rule out, runs the script as before, and the rewrite is unchanged.

## [2.1.1] - 2026-12-08

### Fixed

- The setup skill now names both of the plugin's options, the on/off toggle and the gitignored-file switch, instead of claiming the toggle is the only setting.

## [2.1.0] - 2026-12-05

### Changed

- The normalizer runs from one `PostToolUse` row on exactly `Write|Edit|MultiEdit`, in place of the `PostToolBatch` row, so a `Read`, `Grep`, `Glob`, `Bash` or other tool call now starts no process, and each write starts one and is normalized right after it. Which files it normalizes, `eol_normalizer_enabled` and the rewrite itself are unchanged. Parallel writes to one file in a single batch can see a rewrite between them.

## [2.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-path.sh`, `hook-git.sh`, and `hook-file-path.sh` shared modules in `hooks/eol-normalizer.sh` (#20855). No runtime behavior change.

## [2.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [2.0.3] - 2026-12-03

### Changed

- The `PostToolBatch` row starts bash only when a `Write`, `Edit` or `MultiEdit` call in the batch names a file this plugin handles, through the shared launcher's new `--skip-unless-batch-writes` flag. A batch of only reads, greps and globs now costs the `node` launcher alone, even when it reads such a file. What the hook rewrites, and when, is unchanged.

## [2.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [2.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [1.0.44] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [1.0.43] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.0.42] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [1.0.41] - 2026-11-28

### Changed

- Trimmed `/eol-normalizer:setup` user-invoked frontmatter description (379 -> 118 chars) to a one-line summary without trigger phrasing.

## [1.0.40] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.0.39] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.38] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.0.37] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [1.0.36] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [1.0.35] - 2026-11-18

### Security

- The `git check-attr` call that reads a file's `eol` and `text` attributes passes `--no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null`, so it no longer starts the `core.fsmonitor` command a repository's own config names. `hook-utils.sh`'s repository-root lookups take the same overrides.

## [1.0.34] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [1.0.33] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.0.32] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.0.31] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [1.0.30] - 2026-11-15

### Changed

- The README and setup skill name both configuration options the plugin declares.

## [1.0.29] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.0.28] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.0.27] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [1.0.26] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.0.25] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.5.2] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.0.24] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.23] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.5.8] now name the spell-check plugin `spelling`, its current name.

## [1.0.22] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.21] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.20] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.19] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.18] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.0.17] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.15] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.14] - 2026-11-11

### Changed

- The `setup` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [1.0.13] - 2026-11-11

### Changed

- `setup` points at the live plugin CLI sections for what a reconfiguration rerun prints and how
  each route reports a rejected value, instead of restating them. No behavior change.

## [1.0.12] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.11] - 2026-11-09

### Changed

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.0.10] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.0.9] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.0.8] - 2026-11-08

### Changed

- Repaired stale comments in the line-ending library and clarified two README sentences.

## [1.0.7] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.6] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.5] - 2026-11-05

### Fixed

- `setup check` tells the model to read each option value from the skill text, without restating how Claude Code renders it. Its Bash step cites the 3.2 floor from `hooks/hook-utils.sh` instead of the README.
- `setup check` opens plugin files by the paths it names and never searches the plugin directory.

## [1.0.4] - 2026-11-04

### Fixed

- `setup check` tells the model to read option values from the rendered skill text and never put a `${user_config.*}` string in a shell command. Its Bash step now states the 3.2 floor instead of pointing at the README.

## [1.0.3] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [1.0.2] - 2026-11-04

### Changed

- The setup skill's eval suite moved from `skills/setup/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with git-repository scaffolds and deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [1.0.1] - 2026-11-03

### Changed

- The README no longer restates the gitattributes `text` semantics or git's binary detection window; it points at the gitattributes `text` section instead.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.11.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.11.10] - 2026-11-02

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

## [0.11.9] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.11.8] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure eol-normalizer@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention. The headless toggle-off eval expects that order.

## [0.11.7] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.11.6] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.11.5] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.11.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.11.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.11.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.11.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.11.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.10.5] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.10.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.10.3] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.10.2] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.10.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.10.0] - 2026-10-16

### Added

- `hooks/eol-git-add.test.sh` records why there is no pre-commit entry: `git add` applies the same `.gitattributes` to the stored bytes, so a commit never carries the wrong ending whether or not this hook ran.

### Changed

- The per-edit `PostToolUse` row is replaced by one `PostToolBatch` row that normalizes the line endings of every file a `Write`, `Edit` or `MultiEdit` in the batch named, once, and prints nothing. The "line endings set to LF/CRLF" message and the telemetry envelope are gone. A batch that names no file path costs only the `node` launcher.
- A file that only a `Read` or a shell command named is never rewritten, and a file under `.githooks/` is skipped.
- A missing `jq` now skips silently; `/eol-normalizer:check` reports it.

## [0.9.14] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`.
- Vendored the shared git-hook installer and check lib under `lib/git-hooks/`; nothing uses them until this plugin ships its own git-hook entries.

## [0.9.13] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Replace restated Claude Code docs text with pointer records (exact section anchor, as-of date, recheck trigger) in the check skill and the README.

### Fixed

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

## [0.9.12] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.9.11] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.9.10] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.9.9] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.9.8] - 2026-10-04

### Changed

- **Hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The rewrite notice reads `eol-normalizer: line endings in <file> set to LF.`, or `set to CRLF.` on the CRLF arm.

## [0.9.7] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.9.6] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.9.5] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.9.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.9.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.9.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.9.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.9.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/eol-normalizer:check` and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.

## [0.8.10] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `rewrite-guard.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.8.9] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.8.8] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.8.7] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.8.6] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.8.5] - 2026-10-02

### Changed

- The `eol_normalizer_enabled` option title reads "Normalize line endings on edit", naming what
  the hook does instead of repeating the plugin name, per the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`).

## [0.8.4] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.8.3] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.8.2] - 2026-10-01

### Changed

- **The setup skill, its evals and the hook test describe the missing-`jq` notice as once per session and agent.** The notice is shown once per session and agent and renewed every eighth skip; the wording said once per session.

## [0.8.1] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/eol-normalizer:check`, which probes it.

## [0.8.0] - 2026-10-01

### Added

- **`/eol-normalizer:check` reads whether `jq` resolves for the eol-normalizer hooks.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.7.12] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.7.11] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.7.10] - 2026-09-30

### Changed

- Test-only: the hook suites assert the telemetry envelope through the schema-driven `check_envelope` in the shared test helper `hooks/hook-test-sink.sh` instead of a transcribed field list. No behavior change.

## [0.7.9] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.7.8] - 2026-09-29

### Fixed

- The setup skill's rerun caveat passes the scope `claude plugin list` reports (`user` from the home directory), per the plugin-reconfiguration convention.

## [0.7.7] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.7.6] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.7.5] - 2026-09-29

### Changed

- README: the Behavior list now states the gitignored skip and points at the `eol_normalizer_lint_gitignored` option.
- The setup skill's rerun caveat passes `-s user` per the plugin-reconfiguration convention and names its Verified-version record as the basis, with the verified release and a recheck trigger.
- README: Requirements declare Node.js on `PATH`, and the performance note describes the exec-form row instead of the removed shell-form row, with its measured figures dropped. The setup skill's `check` probes `node`. A missing `node` stays FAIL when the toggle is off.
- Corrected the 0.7.4, 0.6.61 and 0.6.60 entries: resync-only, no behavior change.

## [0.7.4] - 2026-09-28

### Changed

- hook-utils.sh resynced from lib; no behavior change for this plugin. Fleet change: [#4240](https://github.com/melodic-software/claude-code-plugins/issues/4240).

## [0.7.3] - 2026-09-28

### Changed

- README: a missing-tool skip says it fires once per session and agent, renewed every eighth skip, to both Claude and the user ([#4612](https://github.com/melodic-software/claude-code-plugins/issues/4612)).

## [0.7.2] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.7.1] - 2026-09-28

### Changed

- The line-ending row is exec form. `hooks/exec-bash.mjs --run-if-unset-or-true EOL_NORMALIZER_ENABLED` exits 0 before bash when the option is set to something other than `true` ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)).

## [0.7.0] - 2026-09-28

### Changed

- **A file the repository gitignores is left alone by default** ([#4671](https://github.com/melodic-software/claude-code-plugins/issues/4671)). An edit to a gitignored path, such as a `.work/` scratch file, is now not normalized, because a rewrite of an ignored file has no `git checkout` to undo it. Set the new `eol_normalizer_lint_gitignored` option to `true` to act on gitignored files again. A tracked file that matches an ignore pattern stays in scope, and any failure to decide (git absent, no repository, a `check-ignore` error) acts as before. The check is `hook::gitignored_out_of_scope` in the shared `rewrite-guard.sh`, which follows `markdown-format`'s gate: it consults the index and clears an inherited `GIT_DIR`/`GIT_WORK_TREE`. The check costs one git process and runs only when a file actually needs normalizing, so the common already-canonical path pays nothing.

## [0.6.61] - 2026-09-28

### Changed

- hook-utils.sh resynced from lib; no behavior change for this plugin. Fleet change: [#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242).

## [0.6.60] - 2026-09-27

### Changed

- hook-utils.sh resynced from lib; no behavior change for this plugin. Fleet change: [#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528).

## [0.6.59] - 2026-09-27

### Changed

- **`setup` probes `jq` at load time.** The `command -v jq` check runs as pre-computed context, so
  `check` reads the result instead of making a Bash call. The FAIL rules are unchanged, a
  policy-disabled injection falls back to the Bash probe, and any post-remediation re-check
  still probes live. `git` stays a body probe.

## [0.6.58] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.6.57] - 2026-09-25

### Changed

- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- eol-normalizer.sh: with no telemetry sink wired, `git check-attr` runs from the file's own directory with the absolute file path, which answers the same as from the repository root, so the separate `git rev-parse --show-toplevel` process is not started. A relative path, or a wired sink, still resolves the root first.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.6.56] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.6.55] - 2026-09-24

### Fixed

- `hooks/eol-normalizer.test.sh`: `run_hook_env` feeds the hook its payload through a here-string instead of a pipe. On the kill-switch case the hook exits before reading stdin. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). Test only; nothing the plugin ships changes.

## [0.6.54] - 2026-09-24

### Changed

- The opt-in hook row runs `exec bash` on `hooks/eol-normalizer.sh` instead of executing the script,
  so an enabled fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before bash.
  Hook behavior is unchanged (#4442).

## [0.6.53] - 2026-09-24

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.6.52] - 2026-09-23

### Changed

- The `hooks/hooks.json` row reads `eol_normalizer_enabled` in the shell Claude Code runs
  it in and execs `hooks/eol-normalizer.sh` only when the switch is on, so a disabled hook
  no longer starts the script's `env` and bash. The option is spelled brace-free
  (`$CLAUDE_PLUGIN_OPTION_EOL_NORMALIZER_ENABLED`), so the shell reads it from the
  environment at run time and the value is never spliced into the command text, and the
  row pins `"shell": "bash"` because the hooks reference says the shell "Defaults to
  `bash`, or to `powershell` on Windows when Git Bash isn't installed"
  (https://code.claude.com/docs/en/hooks, the `shell` field, verified 2026-09-23). The
  row runs `set +u` first, so an inherited nounset (`SHELLOPTS`, `BASH_ENV`) cannot turn
  an unset option into a failed row. The README's Hook cost accounting section has the
  measurement. The script keeps its own switch for direct invocation, and the matcher,
  timeout and `.gitattributes`-driven file set are unchanged.

## [0.6.51] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.6.50]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.6.49]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.6.48]

### Changed

- The desktop-notification, eol-normalizer, go-format, and github test suites route repeated invocations through shared runner and counter helpers, the eol-normalizer hook derives its status from the taken message directly, and the education workspace lister and firecrawl updater drop a redundant subshell and conjunct, with identical output.

## [0.6.47]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.6.46]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.45]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/setup/SKILL.md` were rewritten. Wording only, with no change to any `.gitattributes` rule, hook arm, or telemetry field. The emitted string `Normalizing line endings...` still matches `hooks/hooks.json` byte for byte, and no heading was touched. Where an entry restates the same vendored `hook-utils.sh` change a sibling plugin carries, this copy takes the wording those already-purged siblings settled on, so the fleet converges rather than splitting. The released sections corrected in place are 0.6.34, 0.6.18, 0.6.16, 0.6.5, 0.6.3, 0.6.2, 0.6.1, 0.6.0, 0.5.9, 0.5.8, 0.5.7, 0.5.6, 0.5.5, 0.5.4, 0.5.2, 0.5.1, 0.5.0, 0.4.0, and 0.2.0: their wording changed, their facts did not.
- **Two entries say what they mean instead of reaching for jargon.** The 0.5.8 temp-tree exemption is "deliberate and required", and the 0.2.0 entry reads "Consumer-side telemetry through `HOOK_TELEMETRY_SINK` is unaffected".
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and every `skills/*/SKILL.md`.

## [0.6.44]

### Changed

- **The hook's prologue moved into the shared `hook::begin`.** Reading the
  payload once from the inherited descriptor, parsing the tool name and file
  path from it, and capturing the start time for the duration measurement were
  hand-written here and in every sibling hook; they now happen in one place.

This hook keeps its own exit arm rather than using the shared `hook::finish`,
and stays outside the shared formatter engine. Its status is derived from
whether the file changed, so folding it in would add a status-derivation flag
no other caller wants, and it runs no formatter binary at all.

## [0.6.43]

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

## [0.6.42]

### Changed

- **The README records why the manifest carries no `if` row (#3411).** The
  sibling formatters filter by extension at the manifest; this hook has no
  extension filter of its own, because `.gitattributes` decides which files
  it normalizes, so the set a declarative filter would reproduce is every
  file and a file-type row would silently stop normalizing whatever it left
  out. The section also records the kernel census on an already-normalized
  Write (no `mktemp`, no `cp`; the plan step decides before any snapshot).
  Documentation only; no hook behavior changes.

## [0.6.41]

### Changed

- **The always-on Write/Edit hook drops leftover helper-capture forks.**
  `repo_root_to` / `repo_relative_path_to` write in-process instead of
  `$(hook::repo_root)` / `$(hook::repo_relative_path)`. GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). The git check-attr
  probe, LF rewrite, and disclosure snapshot are unchanged.

## [0.6.40]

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

## [0.6.39]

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

## [0.6.38]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.6.37]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.6.36]

### Added

- **Telemetry `data.changed`.** The envelope's `data` carries `changed: true|false`,
  the byte verdict the shared rewrite guard already takes for the user-channel
  disclosure: true when the line endings were rewritten, false when no rewrite
  was attempted (no `eol` attribute, `-text`, binary) or the rewrite changed no
  bytes. `action` keeps its meaning (the arm that applies to the file). The key
  is omitted only when the snapshot could not be taken. This is what fills the
  per-session observability report's "Rewrote" block (#3755).
  `docs/conventions/hook-telemetry/data/eol-normalizer.schema.json` gains the
  optional key, and the suite pins it on a normalizing run and a no-op run.
  Carries the synced `rewrite-guard.sh` that records the verdict.

## [0.6.35]

### Changed

- **`hooks/eol-normalizer.sh` reads its kill switch before sourcing the library.**
  `eol_normalizer_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.6.34]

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

## [0.6.33]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.6.32]

### Changed

- **`eol-normalizer.sh`'s `build_data_json` rationale comment is completed to
  the formatter family's canonical text.** It stopped mid-argument, at the
  point where the jq fallback drops the tool and path values rather than
  interpolating them; it now also says why losing them is harmless, since the
  fallback fires only when `jq -n` fails and `hook::emit_telemetry` discards
  the envelope anyway when jq is absent. Adapted for this hook's `$1 = action`
  argument. Comment-only: no code line in this plugin changed.

  The code edits in this group landed on its other two members, a collapsed
  guard in `go-format.sh` and two dead stores in `markdown-format.sh`. Nothing
  in this hook met the bar. Suites stayed green at 51, 54 and 171 with
  baselines byte-identical.

## [0.6.31]

### Changed

- **The banned-process paragraph in the hook suite becomes present tense,**
  stating why each named process must not appear rather than narrating the
  refactor that removed it.
- **One command substitution is reformatted to the repo formatter's canonical
  multi-line form.** This was not intended: editing the file fired this repo's
  own PostToolUse formatter, which reformatted it, and it cannot be reverted
  without a git restore that would also discard the comment fix. It is inert,
  which matters because the substitution wraps an `eval`: the whole file
  minifies to byte-identical output, and a 25-probe differential over empty,
  comment-only, blank-line and line-continuation bodies, a body writing to
  stdout, one returning non-zero, one calling exit, and one unsetting a variable
  under `set -u` found zero divergences in captured value, exit status, or the
  outer variables afterwards. The file moves from shfmt-non-conforming to
  conforming; the suite passes 51 assertions identically either way.

## [0.6.30]

### Changed

- **README carries the hook budget accounting row.** The measured 41.0 to 21.5 spawn-equivalents
  of 0.6.28 and the residual now sit under Requirements, per the hook-budget convention's rule 1.
  Documentation only.

## [0.6.29]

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

## [0.6.28]

### Changed

- **A benign edit costs about half what it did.** This hook matches every
  `Write` and `Edit`, so the process count on the path where there is nothing to
  rewrite is the cost. Sixteen of twenty-seven processes are gone: `eol` and
  `text` resolve in one `git check-attr` instead of two, four `dirname` and one
  `basename` are parameter expansions, two `tr` pipelines are a substitution,
  the NUL sniff's `head`-`tr`-`wc` is one `read`, and an already-normalized file
  no longer reaches the rewrite or the `mktemp`, `cp`, `cmp` and `rm` that
  disclosed it. Measured 41.0 to 21.5 spawn-equivalents on a Windows Git Bash
  host, twelve interleaved trials against an interleaved `bash -c :` floor;
  forks fall 32 to 27 over the same run, and a command substitution costs about
  half a spawn here, so they are counted beside the execs. The README's
  accounting section carries the method and the residual.
- **The library separates deciding from rewriting.** `normalize_eol_plan`
  answers which arm applies and whether the file has work to do;
  `normalize_eol_apply` performs it. `normalize_eol_file` still exists and still
  behaves as before for any caller that wants both in one call. The action a
  plan reports names the arm that applies to the file, not whether bytes moved,
  so telemetry `data.action`, the `ok`/`skipped` status and the mutation
  disclosure all read exactly as they did.
- **A file with nothing to rewrite is no longer opened for writing**, so this
  hook no longer touches its mtime. Recorded as a deliberate deviation: no
  content and no reported message changes, and the suite pins stdout, exit code
  and the resulting bytes as byte-identical.
- The suite gains a traced case pinning the benign path's shape on an already-LF
  Markdown file in a repository whose `.gitattributes` says `eol=lf`: no
  `dirname`, `basename`, `mktemp`, `cp`, `cmp`, `perl`, `head` or `wc`, and a
  ceiling of one external process spawned by the hook's own code, allowlisted to
  the merged `git check-attr`. The ceiling is portable because the trace
  attributes each command to the function frame it ran in, so the shared
  `hook::` path resolver's host-dependent `realpath` and `cygpath` calls sit
  outside the count.
- The directory strip that replaced `dirname` answers `/` for a file directly
  under the filesystem root, as `dirname` did. Without the guard the strip left
  an empty string, which the repo-root resolver read as `.`, the hook process
  CWD. The suite gains a white-box case that runs the hook's own directory
  lines against a root-level path, because no CI host can create one.

## [0.6.27]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.6.26]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.6.25]

### Fixed

- **Telemetry `data.file` can no longer leak an absolute path (#1133).** The
  hand-copied `FILE_REL` block is replaced by `hook::repo_relative_path` in the
  shared `hooks/hook-utils.sh`, which carries the degrade eight of the twelve
  copies lacked: a path the repo-root prefix strip could not make relative
  (mount or symlink mismatch, cygpath disagreement) now comes back as its
  basename instead of an absolute path embedding the developer's username.
  `FILE_REL` reaches only the telemetry payload here, never the rewrite target,
  so which file is normalized is unaffected. Copies stay byte-identical via
  `scripts/sync-hook-utils.sh`.

## [0.6.24]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.6.23]

### Changed

- **Adopted the shared rewrite-guard lib (#3409).** The hand-rolled
  snapshot/compare/release block is replaced by `hooks/rewrite-guard.sh`
  (synced from `lib/rewrite-guard.sh`); the taken disclosure doubles as the
  changed/unchanged verdict behind `EFFECTIVE_ACTION`, and the guard's EXIT
  trap makes the snapshot release structural. Behavior is unchanged.

## [0.6.22]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.6.21]

### Changed

- **Instruction-surface de-slop (#2891, eol-normalizer cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.6.20]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.6.19]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.6.18]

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

### Added

- **`setup` evals:** the skill now ships `evals/evals.json`, covering trigger and routing, the
  happy path, the guardrails it must not cross, and the corrected headless reconfiguration
  guidance ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).

## [0.6.17]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.6.16]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.6.15]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.6.14]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.6.13]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.6.12]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.6.11]

### Added

- **Line-ending rewrites are disclosed on the user channel** when the hook normalizes
  CRLF/LF mismatches, so agents see the mutation instead of silently rewriting (#1256).

## [0.6.10]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.6.9]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.6.8]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.6.7]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.6.6]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.6.5]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN: one visible
  skip notice per session, then exit 0. That is the correct posture for every hook in this plugin,
  so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

## [0.6.4]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.6.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.6.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value, turning `--no-verify<NUL>x` into `--no-verifyx`, so a caller that owns a block/allow
  verdict cannot tell a clean payload from one that carried a NUL, and matches against a token the
  payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.6.2]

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

## [0.6.1]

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

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.9]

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

## [0.5.8]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, its files are still accepted. That covers a `mktemp -d` fixture checkout,
  which is how this repository's own hook suites run. Temp roots come from `TMPDIR` / `TMP` / `TEMP`
  plus the POSIX defaults, canonicalized through the same pipeline the membership comparison
  already uses.
  Synced from `lib/hook-utils.sh`.

## [0.5.7]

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

## [0.5.6]

### Fixed

- **Shared `hook-utils.sh`: an in-project file spelled as a Windows 8.3 short name is no longer
  silently skipped (#1636).** `hook::physical_path` canonicalized with GNU realpath, which under
  Git Bash resolves symlinks but leaves 8.3 short names (`KYLESE~1`) unexpanded, so a short-form
  `file_path`, the shape Claude Code's own scratchpad paths take, failed the
  `CLAUDE_PROJECT_DIR` prefix comparison in `hook::read_file_path` and the hook skipped the file
  silently: no normalization, no notice, no telemetry. The lib now expands short names on
  Windows/MSYS hosts (new `hook::expand_8dot3`, via `cygpath -l`) before the comparison, and
  only when the expanded form actually differs. A legitimate long name containing `~` passes
  through untouched, and a genuinely out-of-project file is still skipped: that
  defense-in-depth scoping is deliberate and preserved. 8.3 generation is a per-volume property
  (`fsutil 8dot3name query`), so the defect was live only for checkouts on a volume that
  generates short names, and invisible to contributors whose checkouts sit on one that does
  not. Synced from `lib/hook-utils.sh`.

## [0.5.5]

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
  progress: its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`; this plugin's own hook behavior is otherwise unchanged.

## [0.5.4]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, no hook behavior change. Part of #1527 (`eol-normalizer.test.sh`).

## [0.5.3]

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
  telemetry/audit-only, so no guard or formatter block/allow behavior changes.

## [0.5.2]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.5.1]

### Changed

- Sync of the shared `hook-utils.sh`: the git-option parser distinguishes `--config-env`
  (an env-var name) from `-c`/`--config` (an inline value), and a `--config-env` alias for
  a guarded subcommand is refused by shape rather than by resolving the environment
  variable's value (`#740`). No behavior change for this plugin: it does not inspect git
  config values; shipped so consumers receive the shared library update.

## [0.5.0]

### Added

- **`statusMessage` declared on the hook's `hooks.json` handler** (hook-observability
  convention, `docs/conventions/hook-observability/`): a spinner label ("Normalizing
  line endings...") now shows while the hook runs. Config-only, no runtime behavior
  change.

## [0.4.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.4.1]

### Changed

- Hook stdin is read via the shared `hook::buffer_stdin` helper (bounded `read -t`,
  default 2s) instead of a bare `cat`, so a Windows Win32-pipe late-EOF stall can no
  longer hang the hook indefinitely. Empty or timed-out stdin exits as a skip, matching
  the existing empty-payload behavior.

## [0.4.0]

### Added

- **`/eol-normalizer:setup` skill** (fleet conformance wave, dim 8). A uniform check-centric
  setup contract: `check` (default, read-only) reads both the hook and its sourced
  `normalize-eol.sh` library as the single source of truth and reports a PASS/FAIL/INFO table
  for Bash, `jq`, `git` (FAIL when absent: the hook silently no-ops without it, so the check
  is the only visibility), the governing `.gitattributes` `eol=` policy, and the
  `eol_normalizer_enabled` toggle. `apply` is idempotent and pure guidance: every
  prerequisite is a system tool, so it installs nothing and writes nothing (never
  `.gitattributes`).

## [0.3.1]

### Changed

- Shared `hook-utils.sh` resynced from the repository library (no behavior
  change in this plugin's hook).

## [0.3.0]

### Changed

- **Missing jq now skips visibly** (prerequisite-visibility wave; doctrine: a
  silently skipped feature is a defect). Without `jq` the hook cannot parse its
  input, so it now surfaces a once-per-session notice to both Claude
  (`additionalContext`) and the user (`systemMessage`) instead of silently
  disabling normalization. Notice dedup state lives under
  `${CLAUDE_PLUGIN_DATA}/skip-notices`.
- Shared `hook-utils.sh` resynced with the new prerequisite-visibility helpers
  (jq-free notice emitters, once-per-session gate, jq gate).
- README now declares the full hook runtime: Bash (Git Bash on native Windows),
  `jq`, and git, with the no-git-repo case classified as a quiet not-applicable
  rather than a missing prerequisite.

## [0.2.0]

### Changed

- **Kill switch migrated to native `userConfig`** (the fleet-wide kill-switch doctrine
  ruling). The hook's toggle is now the `eol_normalizer_enabled` boolean (default `true`),
  read by the hook through the native `CLAUDE_PLUGIN_OPTION_EOL_NORMALIZER_ENABLED`
  hook-process mirror. Configure interactively with `/plugin configure eol-normalizer`
  or headless via `claude plugin install --config KEY=VALUE`.
- **BREAKING:** the `HOOK_EOL_NORMALIZER_ENABLED` environment variable is retired
  and no longer read. A consumer that set it in a settings `env` block must
  re-express the value as the matching `userConfig` option.
  Zero-config behavior is unchanged (normalization on, same defaults).
  Consumer-side telemetry through `HOOK_TELEMETRY_SINK` is unaffected.
