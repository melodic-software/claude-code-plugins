# Changelog

All notable changes to the `session-telemetry` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.1.18] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.1.17] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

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

- `plugin.json` declares the mods floor as `engines["claude-code"]`, `">=2.1.287"`. Claude Code 2.1.323 and later read it and do not install, update or load the plugin outside that range; 2.1.76 through 2.1.322 ignore it, so the audit rows still run there, and 2.0.15 through 2.1.75 refuse to load a manifest that has it, so the audit command hooks in `hooks/hooks.json` and the SessionStart sink-launcher refresh, which loaded on those builds before, no longer load there.

## [0.1.10] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.1.9] - 2026-11-19

### Changed

- `hooks/session-telemetry-test-helpers.sh` is now a generated copy of the marketplace's `lib/hook-test-helpers.sh`, shared with plugin-diagnostics. Its functions behave as before; the explanatory comments moved out.

## [0.1.8] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [0.1.7] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [0.1.6] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups and `harness-ops-paths.sh`'s two `git rev-parse` calls pass the overrides `hook::git_untrusted` uses, so those calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as the ignore check already does.

## [0.1.5] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [0.1.4] - 2026-11-17

### Fixed

- `measure-hook-log-budget.sh` waits on each parallel hook row and append job by pid and exits 3 when one fails, instead of timing a failed run into `parallel_wall_*` or reporting a short append line count.

## [0.1.3] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.1.2] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.1.1] - 2026-11-17

### Fixed

- With `session_event_log_categories` set, the session event log's hooks module registers only the events in those categories, plus `SessionEnd` for retention, so an event outside them starts no process. Where the built-in guard `sec-default` holds `classic.*` events, it now holds only the events you chose. `SessionEnd` writes its record only when `session` is listed. The README says where the guard loads and which administrator actions let the log run there.

## [0.1.0] - 2026-11-16

### Added

- The `session-telemetry` plugin, off by default: the session-wide recorder harness-ops carried. Eight `*-audit` rows emit the hook-telemetry envelope for API errors, config changes, instruction loads, permission denials, compactions, tool failures and skill use (the Skill tool and slash-command expansion); the reference sink writes the hook log root; the hooks module keeps the default-off per-session hook event log and its SessionEnd retention. Its options are the ones those hooks had in harness-ops, under the same names: set them again for `session-telemetry@<marketplace>`.
- `HOOK_TELEMETRY_SINK=@session-telemetry` resolves to the launcher this plugin keeps in its data directory; `@harness-ops` resolves to the same launcher, so existing wiring keeps working.
- `skill-usage.jsonl` is size-capped: past the new `skill_usage_max_bytes` option (default 10485760) it moves to `skill-usage.jsonl.1`, replacing any older `.1`, the rule `hook-events.jsonl` follows. A store at the repo root (`skill_usage_dir=.`) keeps the store, its `.1` and its `.lock` out of `git status`. A writer that waits 2 s for the store's lock without getting it appends the row unlocked instead of dropping it.
- At each session start the plugin writes `options.json` in its data directory, the options its hooks run with, so a skill in another plugin can find the records (`docs/contracts/session-telemetry-data`).

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.
