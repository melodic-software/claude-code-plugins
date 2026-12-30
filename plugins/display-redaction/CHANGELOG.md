# Changelog

All notable changes to the `display-redaction` plugin.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.17] - 2026-12-30

### Fixed

- An entry of `extra_patterns` with a closing bracket that has no opening one is skipped and counted like any other invalid pattern. Before, an entry such as `)x|` stopped the mod from loading, so nothing was masked.

## [0.2.16] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`.

## [0.2.15] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.2.14] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mod-hook-enabled.ts`.

## [0.2.13] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

## [0.2.12] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.2.11] - 2026-12-23

### Changed

- Masking skips the color-code pass for text that has no color codes, so long messages draw faster.

## [0.2.10] - 2026-12-23

### Changed

- Simplified how the hook on/off setting is read; behavior is unchanged.

## [0.2.9] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.2.8] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.2.7] - 2026-12-21

### Changed

- Synced shared helpers (`mod-hook-enabled.ts`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.2.6] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [0.2.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.2.4] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.2.3] - 2026-12-08

### Fixed

- The mod and its tests import sibling modules by their `.js` path, so `claude plugin validate --strict` passes without TS5097 errors.

## [0.2.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.2.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.2.0] - 2026-11-28

### Added

- Add `display_redaction_enabled` boolean on/off setting (default `true`) with security policy-floor semantics (repository `false` ignored) via shared `mod-hook-enabled.ts`, plus `schemas/display-redaction.schema.json`.

## [0.1.22] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.1.21] - 2026-11-21

### Changed

- `plugin.json` declares the mods floor as `engines["claude-code"]`, `">=2.1.287"`. Claude Code 2.1.323 and later read it and do not install, update or load the plugin outside that range; 2.1.76 through 2.1.322 ignore it, and 2.0.15 through 2.1.75 refuse to load a manifest that has it.

## [0.1.20] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.1.19] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.1.18] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.1.17] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.1.16] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.1.15] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.1.14] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.1.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.1.12] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.1.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.1.10] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.1.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.1.8] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.1.7] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.1.6] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.1.5] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.1.4] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`. This plugin declares neither kind, so its behavior is unchanged.

## [0.1.3] - 2026-10-17

### Fixed

- The test that the worst accepted extra patterns run in linear time no longer fails when a shared CI runner is under load: each pass times both text sizes back to back, the least disturbed pass counts, and the test may run for up to 60 seconds. A quadratic pattern still fails it.

## [0.1.2] - 2026-10-17

### Fixed

- A new `prerequisites.json` declares the Claude Code 2.1.287 floor the mod needs, so `/harness-ops:prerequisites` names an older Claude Code instead of the mod silently not loading.

## [0.1.1] - 2026-10-17

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.1.0] - 2026-10-11

### Added

- A mod that masks email addresses and secret-shaped text (`sk-` keys, `ghp_`/`gho_`/`ghu_`/
  `ghs_`/`ghr_`/`github_pat_` tokens, `xox*` Slack tokens, `AKIA` AWS key IDs, JWTs, PEM and PGP
  private-key blocks) in what Claude Code draws: replies, prompts, tool calls and output, command
  output, question prompts and info notices, including a match right after a terminal color code.
  It masks the screen only, and a hook that fails draws the row's text as `[hidden]`.
- The `mask_style` option: `block`, the default, draws each match in replies, prompts and command
  output as a solid bar that shows the value on hover, as the hide-email mod in Anthropic's "Mods
  in Claude Code" video does; `text` draws `[hidden]`, which tool rows always use.
- `block` uses the video's exact colors only where the terminal advertises full color
  (`COLORTERM` is `truecolor` or `24bit`), and theme colors otherwise.
- The `extra_patterns` option for your own patterns; a pattern that could backtrack too long is
  skipped, and each runs over bounded windows of the text.
- `/display-redaction on` and `/display-redaction off` for the current session.
