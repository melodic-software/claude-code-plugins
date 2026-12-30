# Changelog

All notable changes to the `plugin-diagnostics` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.1.14] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`.

## [1.1.13] - 2026-12-28

### Changed

- Save each hook failure the `Stop` audit detects as a redacted `harness-problem.v1` record in `${CLAUDE_PLUGIN_DATA}/hook-failure-audit/failures-<YYYYMMDD>.jsonl` (newest 200 per day, 7 days), written by the bundled `lib/report-harness-problem.sh`. Secrets are redacted from the hook command and stderr before either is cut, in the record and in the warning.
- Report a crashing prerequisite probe from `prerequisites-fleet.mjs`, quoting the error line rather than the path and source line Node prints first, and add initial `evals/` coverage.

### Fixed

- The `Stop` audit saves one record per failed hook, each with its own hook name, exit status and stderr, instead of one record that joined them all and was cut at 300 characters.
- A crashing prerequisite probe's notice names its error line even when that line arrives after a large block of stderr or is split across two reads.

- `lib/report-harness-problem.sh` gives each report its own `obs_id`, so two runs that report the same problem both stay in the findings buffer, and writes a lane file whole or not at all, leaving no `.tmp.*` file when the write fails.
- `lib/report-harness-problem.sh` redacts credential flags (`--token <value>`, `--password <value>`, `--api-key <value>`), `Authorization: token` headers, Hugging Face, PyPI and Slack app tokens, and Slack webhook URLs.
- `lib/report-harness-problem.sh` lets only one writer hold its lock directory where neither `flock` nor perl is available and `mkdir` reports success to two racing callers, as uutils coreutils does.

## [1.1.12] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-stdin.sh`.

## [1.1.11] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/enabled-plugin-roots.mjs`, `lib/plugin-options.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [1.1.10] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [1.1.9] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

### Removed

- The prerequisite notice no longer reads `SESSION_SETTINGS_FILE`, which only the retired
  `plugin-profiles` plugin set.

## [1.1.8] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `hook-failure-audit.sh` says that it did not run when its jq program is missing.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.1.7] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [1.1.6] - 2026-12-23

### Changed

- Finding the enabled plugins resolves the project folder once instead of once per install record.

- The hook failure audit starts one `jq` process fewer when it reports a failure; its messages are unchanged.

## [1.1.5] - 2026-12-23

### Changed

- The README says when it was seen that a marketplace update does not install this plugin, without a link to a repository decision record.

## [1.1.4] - 2026-12-23

### Fixed

- The session-start prerequisites notice runs synchronously again. An async hook's `systemMessage` goes to Claude and is not shown to the user, so nobody saw which tools were missing.
- `hook-failure-audit` stays async and now asks Claude to tell the user which hook failed. The README no longer calls its message user-facing.

## [1.1.3] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [1.1.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.1.1] - 2026-12-21

### Changed

- Synced shared helpers (`enabled-plugin-roots.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [1.1.0] - 2026-12-20

### Added

- Forward `CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH` from `prerequisites-fleet.mjs` to probed plugins when `git_hooks_auto_refresh` is enabled.

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [1.0.6] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `prerequisites-fleet.mjs` hook in the background (`"async": true`) while keeping `node-notice` synchronous, record both modes in `README.md`, and verify both in `prerequisites-fleet.test.mjs` (#20552, #20649).

### Fixed

- Cap `hook-failure-audit.sh` warm-path transcript reads at
  `HOOK_FAILURE_AUDIT_TAIL_BYTES` (default 2,000,000 bytes), falling back to
  the capped tail scan and advancing the cursor to the end when transcript
  growth exceeds the cap.

## [1.0.5] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The shared stdin reader reports a stdin that stays open and sends no byte for the whole read timeout as a timeout, with a "BLOCKED:" line on stderr, instead of an empty payload. This plugin's hooks still skip the call on any failed read, so apart from that line they behave as before. A stdin that closes with no bytes is still read as empty ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).

- `hook-failure-audit`: the 7-day state prune runs once a day even when there is nothing to report.

## [1.0.4] - 2026-12-06

### Changed

- The hook stdin timeout option now reads "Stdin read timeout (seconds)" in /config, short enough to show in full.

## [1.0.3] - 2026-12-04

### Changed

- Sync `hooks/hook-stdin.sh` to restore `readonly HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10` after removing `lib/hook-utils.sh` coexistence (#20855).

## [1.0.2] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-stdin.sh`, `hook-telemetry.sh`, and `hook-output.sh` shared modules in `hooks/hook-failure-audit.sh` (#20855). No runtime behavior change.

## [1.0.1] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [1.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.
  `hook-failure-audit` still emits its envelope to any sink `HOOK_TELEMETRY_SINK` names by path.

## [0.1.17] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.1.16] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [0.1.15] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.1.14] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [0.1.13] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.1.12] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.1.11] - 2026-11-21

### Changed

- **The hook-failure audit's docs no longer say Claude Code shows hook failures to nobody.** The README and the hook's header now say that Claude Code shows a `<hook name> hook error` notice for a non-blocking error on events such as `PreToolUse`, and that Claude Code 2.1.327 fixed failing hooks showing nothing for `SubagentStop` in background agents, `SessionEnd` at `/clear` and `/resume`, and `CwdChanged` and `FileChanged` in fullscreen. They name what the audit still adds: failures on events that show no notice, exec-failure signatures past the notice's stderr cut, and each failure's class and remedy. Detection is unchanged ([#17903](https://github.com/melodic-software/claude-code-plugins/issues/17903)).

## [0.1.10] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.1.9] - 2026-11-19

### Changed

- `hooks/plugin-diagnostics-test-helpers.sh` is now a generated copy of the marketplace's `lib/hook-test-helpers.sh`, shared with session-telemetry. The hook test suites no longer read the machine's global or system git config: the helper now sets `GIT_CONFIG_GLOBAL` to `/dev/null` when unset and `GIT_CONFIG_NOSYSTEM=1`. The explanatory comments moved out.

## [0.1.8] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [0.1.7] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [0.1.6] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [0.1.5] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [0.1.4] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.1.3] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.1.2] - 2026-11-17

### Fixed

- The SessionStart prerequisite notices no longer name a plugin the session's `--settings` file turns off, such as one a plugin profile session leaves out. The prerequisite reader reads the file `SESSION_SETTINGS_FILE` names after the project-local settings and before managed ones; unset, or naming a missing or unreadable file, it adds nothing ([#16673](https://github.com/melodic-software/claude-code-plugins/issues/16673)).

## [0.1.1] - 2026-11-16

### Fixed

- "On by default" applies to a new install only: a marketplace update does not install plugin-diagnostics where the marketplace was already installed (seen on Claude Code 2.1.325, 2026-11-15). An existing install runs `claude plugin install plugin-diagnostics@melodic-software`. The README says the same.

## [0.1.0] - 2026-11-16

### Added

- The `plugin-diagnostics` plugin, on by default: reports why installed plugins cannot run. At the end of each turn it warns once per session per hook about a hook that failed to launch or exited non-zero without Claude Code showing it; at session start it says when `node` is missing and runs each enabled plugin's declared prerequisites probe, as one notice. These rows were harness-ops'; `hook_failure_audit_enabled` and `stdin_read_timeout` keep their names: set them again for `plugin-diagnostics@<marketplace>`.

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.
