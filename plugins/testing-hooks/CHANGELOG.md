# Changelog

All notable changes to the `testing-hooks` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.1.19] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [0.1.18] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `plugins/testing/hooks/scanner-run.sh`, `plugins/testing/scripts/resolve-config.sh`, `plugins/testing/skills/audit/scripts/cant-fail-config-layers.sh`.

## [0.1.17] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-stdin.sh`, `lib/resolve-convention-home.sh`.

## [0.1.16] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `plugins/testing/skills/audit/scripts/cant-fail-config-layers.sh`, `plugins/testing/skills/audit/scripts/cant-fail-scan.sh`.

## [0.1.15] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.1.14] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The program that writes the JSON report of `cant-fail-scan.sh` is in its own file, `findings-json.awk`. The scan stops with exit 2 and names the file when it cannot read it.

- Both links to the `testing` plugin's README are now full GitHub URLs, so they open from an installed copy.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [0.1.13] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- The `test-weaken` hook applies a testing config kept in the convention home the repository binds, and keeps its log in its own plugin data directory when Claude Code does not name one.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Scripts carry fewer comments and fewer lint suppressions. Nothing a user runs changed.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `test-weaken.sh` reports an error when it cannot read the report of its scanner.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.1.12] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.1.11] - 2026-12-23

### Changed

- Start one process fewer per checked edit in the `test-weaken` hook once its marks directory exists.

## [0.1.10] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Scan test files for tests that cannot fail with less repeated work per shell and script line; findings and exit codes are unchanged.

## [0.1.9] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.1.8] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.1.7] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.1.6] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [0.1.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `cant-fail-scan.sh` updated to resolve paths from script location without deep parent traversal; no functional change.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.1.4] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- The shared stdin reader reports a stdin that stays open and sends no byte for the whole read timeout as a timeout, with a "BLOCKED:" line on stderr, instead of an empty payload. This plugin's hooks still skip the call on any failed read, so apart from that line they behave as before. A stdin that closes with no bytes is still read as empty ([#22094](https://github.com/melodic-software/claude-code-plugins/issues/22094)).

- `test-weaken`: marks older than 7 days are pruned once a day, and the log rotates at 1 MB.

## [0.1.3] - 2026-12-14

### Changed

- **`test-weaken` advisory names the next step.** When an edit weakens tests without adding a `test-change:` marker, it says to add the marker with the reason if the change is deliberate, or else to restore the tests and fix the code.

## [0.1.2] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [0.1.1] - 2026-12-09

### Changed

- `test-weaken.sh` is now the canonical copy of the guard, since `testing` no longer ships it, and the README says to set `test_guards_enabled` under `testing-hooks@melodic-software` instead of `testing@melodic-software`.

## [0.1.0] - 2026-12-09

### Added

- The `testing-hooks` plugin: the `test-weaken` edit guard from `testing`, with no skills, so it can stay on while the testing skills stay off. It carries the PreToolUse rows for every test file the shipped adapters claim and the `test_guards_enabled` and `stdin_read_timeout` options, and behaves as it did in `testing`. Turn it on with `test_guards_enabled` for `testing-hooks@melodic-software`; while `testing` still ships the same hook, turn the option on in only one of the two.
