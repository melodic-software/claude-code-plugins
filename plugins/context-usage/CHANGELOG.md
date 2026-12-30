# Changelog

All notable changes to the `context-usage` plugin.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [9.0.11] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [9.0.10] - 2026-12-28

### Changed

- Raise the 1M-window `light_max_tokens` ceiling in `hooks/zone-defaults.ts` from `128_000` to `300_000` tokens, a declared judgment: 128K is 12.8% of a 1M window, so sessions read `moderate` far below the 500K `heavy` edge. `reference/reader-contract.md` records the reason and its worked example uses the new edges.

## [9.0.9] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [9.0.8] - 2026-12-26

### Changed

- The reader contract says that a window with no class row uses the percentage edges for the zone, and lists a null `used_percentage` once, as unknown.

## [9.0.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [9.0.6] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- Shared `hook-test-sink.sh` synced (dropped retired `legacy conventions-home envelope schema` fallback); no behavior change.

- Shared `hook-test-sink.sh` synced after moving hook-telemetry envelope schema to `schemas/hook-telemetry/envelope.schema.json`; no runtime behavior change.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [9.0.5] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [9.0.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [9.0.3] - 2026-12-23

### Changed

- The reader contract no longer quotes outdated upstream text for `DISABLE_COMPACT`; it points to the docs row instead. It also names the current CI job for the zone drift check.

## [9.0.2] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- The compaction hook starts one fewer subshell, and duplicate code in the zone and snapshot hooks is removed; behavior is unchanged.

## [9.0.1] - 2026-12-23

### Changed

- `/context-usage:setup` says "while its hook option is false" where it said that the kill switch is off.

## [9.0.0] - 2026-12-23

### Removed

- **Breaking:** the plugin no longer reads or moves the `~/.claude/context-guard/` directory it used before its rename to `context-usage`. The module no longer falls back to a `zones.json` or a compaction marker there, `scripts/context-zone.sh` no longer falls back to a snapshot there, `/context-usage:setup check` drops its row for that directory, and `/context-usage:setup apply` no longer moves it. If you still have that directory, move it by hand: create `~/.claude/context-usage/context/` with mode 700; move `~/.claude/context-guard/zones.json` to `~/.claude/context-usage/zones.json` unless that file already exists; move each `~/.claude/context-guard/context/*.compacted` file to `~/.claude/context-usage/context/`, never over one already there; if your `statusLine` runs `~/.claude/context-guard/cache-line.mjs`, run `/context-usage:setup apply cache-line` and change that path to `~/.claude/context-usage/cache-line.mjs`. Then end any session still running the plugin under its old name and delete `~/.claude/context-guard/`.

## [8.2.6] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [8.2.5] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [8.2.4] - 2026-12-21

### Changed

- Split `reference/reader-contract.md` along its H2 boundary into `reference/reader-contract.md` (reader interface, snapshot shape, capability detection, occupancy/combination rule, module behavior, evidence-degraded marker) and companion `reference/reader-contract-semantics.md` (compaction semantics, prompt cache, `zones.json` tuning, session-id discovery, idle/no-writer sessions, invariants, and consumers) so both files stay under the single-Read-page spoke cap, and updated internal and caller links.

## [8.2.3] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [8.2.2] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [8.2.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- **The README warns about `zone_line_data` figures on Sonnet 5.5.** Beside the option, a note says that in an interactive Sonnet 5.5 session a line carrying `tokens` or `percent` reads as a countdown, which can lead the model to stop or trim its work early, and that no A/B run has measured how well the reassurance line offsets it. The option, its `zone` default and the lines it sends are unchanged.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [8.2.0] - 2026-12-19

### Changed

- Write context-usage snapshots and run their hourly 14-day prune in process through `$.fs` (`hooks/snapshot-writer.ts`: lock via `$.fs.write(..., { ifVersion: 0 })`, atomic temp file + retried `$.fs.rename`, `$.fs.list`/`$.fs.remove`), eliminating the per-write `node lib/write-snapshot.mjs` child process (`0` spawns per minute for snapshot writes) and removing the plugin's copy of `lib/write-snapshot.mjs`.
- Raise the plugin's Claude Code minimum version floor (`engines["claude-code"]` and `prerequisites.json`) from `2.1.287` to `2.1.333`, which adds `$.fs.rename`, `$.fs.remove`, and `ifVersion` writes; `node` remains required only for the `PostCompact` marker settings hook.

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [8.1.10] - 2026-12-15

### Changed

- **Zone lines with figures add a reassurance line when auto-compaction is on.** With `model_notices` on, a carrier whose verdict line holds `zone_line_data` percent or tokens, read against the auto-compact window, ends with one line saying context use alone is no reason to stop or trim the task, and that compacting or handing off stays a choice for the model and the person. A window size alone, auto-compaction off or unknown, or the operator-mode offer the person sends adds no line.

## [8.1.9] - 2026-12-14

### Fixed

- **The cloud and headless capture record no longer calls one path "the conservative path".** The bullet's heading now says the fail-open rule is unchanged, which is what its body states.

## [8.1.8] - 2026-12-14

### Fixed

- **`unknown` has one definition across the reference documents.** The reader contract and the cloud and headless capture record say `unknown` means there is no reading and each consumer takes the path it states for that case, in place of sentences that gave every consumer one fixed conservative route.

## [8.1.7] - 2026-12-14

### Changed

- **`setup`: explains why it reads named files instead of searching the plugin directory.** A search passed the deeply nested plugin cache path can fail to start on some hosts, while reading a named file still works.

## [8.1.6] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [8.1.5] - 2026-12-09

### Fixed

- The reader contract says `unknown` is no reading, evidence of neither a full nor an empty window; each consumer states its own handling, and none substitutes its own estimate.

## [8.1.4] - 2026-12-08

### Changed

- The reader contract states that a mod's `$.session.usage()` carries part of the prompt cache state as `promptCache` from Claude Code 2.1.333 on, without the hit ratio or miss counts, and is rechecked against Claude Code 2.1.339.

## [8.1.3] - 2026-12-08

### Fixed

- `claude plugin validate --strict` passes: the hooks import sibling modules by their `.js` names, the tests type their bodies and guard the shipped band rows, a declaration file types the shared reader fixture, and the shared `context-zone-reader.ts` narrows the zone word it publishes. No hook or test behavior changes.

## [8.1.2] - 2026-12-08

### Fixed

- The setup check and reader contract now match the module: `staleness_seconds` alone in zones.json loads silently, an unreadable zones.json shows a `head:` error, old key names carry no end date, and the cloud note says only the module (not the plugin's hooks) is untested there.

## [8.1.1] - 2026-12-07

### Changed

- Synced shared `context-zone.fixtures.mjs` constant cleanup for enforcing `no-magic-ids` with no behavior change.

## [8.1.0] - 2026-12-05

### Changed

- The snapshot is `schema_version` 2 and adds `valid_until` (`captured_at` plus the staleness seconds), so readers carry no staleness number, and `context_window.auto_compact_threshold`, `auto_compact_source` and `basis_source` (`auto_compact`, `full_window` or `fallback`). The status tool and `/context-usage` report the same fields.
- `bands.light_max_tokens` and `bands.moderate_max_tokens` are now the effective token edges: the lesser of the class row and the percent of the auto-compact window, held one token under the auto-compaction threshold. A 400000-token auto-compact window on a 1000000-token model no longer publishes an unreachable moderate edge; switching back restores the class row. Clamping to the threshold shows one toast. Approach lines use the same edges.
- Every shipped zone default lives in `hooks/zone-defaults.ts`; `zones.json` still overrides it key by key. `scripts/zone-defaults-ssot.test.sh` fails if a default is copied into the zone code or its readers.

## [8.0.0] - 2026-12-04

### Changed

- **Breaking:** the module computes the snapshot's `context_window.used_percentage` itself, as `total_input_tokens` over the auto-compact window, rounded and capped at 100, and never reads the percentage the mods API reports. It matches the status line's meaning since Claude Code 2.1.336 and stays fixed if an upstream percentage changes basis again. The window it measures against is published as `context_window.auto_compact_window`, and the status tool returns it too.
- **Breaking:** `bands.auto_compact_window` is gone. A reader of that key, such as a status line, reads `context_window.auto_compact_window` instead.
- The percentage edges, `thresholds` and approach margin in `zones.json` are no longer rescaled for a lowered auto-compact window: they are percentages of that window as written. The fallback resolver `scripts/context-zone.sh` compares `used_percentage` with them unscaled. Token bands are unchanged.

## [7.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh` and `hook-telemetry.sh` shared modules in `hooks/post-compact-mark.sh` (#20855). No runtime behavior change.

## [7.0.4] - 2026-12-03

### Changed

- The reader contract no longer says a 400000-token window puts the auto-compact trigger at 40% of a 1M window: the window caps there and compaction runs a little before it. It also points at the default thresholds, since Claude Code 2.1.334 makes that window the `auto` default on many current 1M models (#20410).

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [7.0.3] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [7.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [7.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [7.0.0] - 2026-12-01

### Removed

- **Breaking:** the hooks module's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now send nothing, from the module and from
  `post-compact-mark` alike. Wire a sink by its path instead.

## [6.1.13] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [6.1.12] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [6.1.11] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [6.1.10] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [6.1.9] - 2026-11-28

### Changed

- Trimmed `/context-usage:setup` user-invoked frontmatter description (669 -> 146 chars) to a one-line summary without trigger phrasing.

## [6.1.8] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [6.1.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [6.1.6] - 2026-11-23

### Changed

- `scripts/check-mod-load.sh` now runs the shared mods-floor check (`lib/mod-load-check.sh`, generated from the repository's `lib/`); its rows, wording and exit codes are unchanged.

## [6.1.5] - 2026-11-21

### Fixed

- `hooks/post-compact-mark.sh` no longer writes the main session's `.compacted` marker when a subagent compacts. Claude Code 2.1.323 and later send `agent_id` on PostCompact for a subagent compaction, and the hook now exits without writing when that field is set. A main-session compaction still writes the marker, including one under `--agent`, whose payload has `agent_type` but no `agent_id`. Builds before 2.1.323 send no `agent_id` on any compaction, so there a subagent compaction still marks the main session. `reference/reader-contract.md` states the skip.

## [6.1.4] - 2026-11-21

### Changed

- `plugin.json` declares the mods floor as `engines["claude-code"]`, `">=2.1.287"`. Claude Code 2.1.323 and later read it and do not install, update or load the plugin outside that range; 2.1.76 through 2.1.322 ignore it, and 2.0.15 through 2.1.75 refuse to load a manifest that has it. `scripts/check-mod-load.sh` still checks the floor from `prerequisites.json`, because the builds below the floor do not read the field.

## [6.1.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [6.1.2] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [6.1.1] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

### Fixed

- The README points at the 2.1.323 changelog entry, which removed the `subagentStatusLine` setting.

## [6.1.0] - 2026-11-18

### Added

- draw the zone crossing as a compact row with buttons in Desktop

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [6.0.11] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [6.0.10] - 2026-11-18

### Changed

- The README, the setup skill and the capture-channel and reader references now point at the upstream page instead of restating it in five places: whether an options change reloads the module, whether installing Claude Code puts `node` on `PATH`, which sessions run a mod and what `$.session.usage()` reports (in the capture verdict), whether plugins load in a Desktop WSL session, and when the statusline percentage is computed. Those pointer records carry no as-of date or recheck trigger. The dated channel table is unchanged. No behavior change.

## [6.0.9] - 2026-11-18

### Fixed

- `reference/cloud-headless-capture.md` no longer lists `subagentStatusLine` stdin as a channel that carries per-subagent token figures. Claude Code 2.1.323 removed the setting, and the status line page no longer documents it, so the row now records the removal and cites the 2.1.323 changelog entry.

## [6.0.8] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [6.0.7] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [6.0.6] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, resolve to the session-telemetry launcher; a launcher in a harness-ops data directory is not run.

## [6.0.5] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [6.0.4] - 2026-11-15

### Changed

- The `status` tool description lists every line the model_notices option adds: when the zone
  worsens, nears a boundary or passes a zones.json threshold, and the restatement after a resume,
  reload or compaction.
- Reference docs drop issue numbers and "no longer" phrasing.

## [6.0.3] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [6.0.2] - 2026-11-13

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `rate-limits@melodic-software` id, the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.
- Corrected in place: the released entries [0.12.0], [0.7.73], [0.7.62], [0.7.60], [0.7.56], [0.7.54], [0.7.53], [0.7.51], [0.7.31], [0.7.28], [0.5.3], [0.4.0], [0.3.0] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [6.0.1] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [6.0.0] - 2026-11-13

### Changed

- **Breaking:** the plugin is renamed `context-usage`, after what it reports. Install it as `context-usage@melodic-software`; the slash commands are `/context-usage` and `/context-usage:setup`, and the status tool is `mcp__context-usage__status`. The options `context_usage_hooks_enabled`, `context_usage_band` and `context_usage_toast` (variables `CLAUDE_PLUGIN_OPTION_CONTEXT_USAGE_*`) replace the three options that carried the earlier name; `model_notices`, `zone_report_mode` and `zone_line_data` keep their names. On a machine managed by the operator's dotfiles, saved values move to the new keys on the next converge. On any other machine they do not carry over: set the three `context_usage_*` options again, then run `/context-usage:setup apply` once.
- **Breaking:** the per-session snapshots, compaction markers, `zones.json` and the `cache-line.mjs` copy now live in `~/.claude/context-usage/`. `/context-usage:setup check` reports a directory left under the earlier name as drift, and `/context-usage:setup apply` moves `zones.json` unchanged, refreshes `cache-line.mjs`, prints any `statusLine` edit, and removes the old directory. It also moves each session's compaction marker, never over one already in the new directory, and leaves the old directory while a session there wrote within the 10-minute staleness window. Run it once on a machine whose dotfiles did not migrate it. Until then the module also reads the operator's `zones.json` and a session's compaction marker from the old directory, so a session compacted before the update and resumed after it still reports `evidence_degraded`. Readers of the snapshot (`lib/context-zone.sh` and its copies) fall back to the old directory while a session that started before the update still writes there, reading `zones.json` from the new directory, else the old one.
- Corrected in place: the changelog title and the released entries [0.1.0], [0.2.0], [0.3.0], [0.4.0], [0.4.7], [0.5.0], [0.5.3], [0.7.0], [0.7.14], [0.7.17], [0.7.21], [0.7.40], [0.7.62], [0.7.69], [0.7.71], [0.7.73], [0.7.85], [0.7.88], [0.8.0], [0.8.1], [0.10.0], [0.11.0], [0.12.0], [0.12.1], [0.12.2], [0.13.4], [0.14.0], [0.15.0], [0.17.0], [1.0.0], [1.0.2], [1.0.9], [1.2.0], [2.0.0], [3.0.4], [3.0.6], [4.0.0] now use the name context-usage.

## [5.0.8] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.4.3] now name the spell-check plugin `spelling`, its current name.

## [5.0.7] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [5.0.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [5.0.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [5.0.4] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [5.0.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [5.0.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [5.0.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [5.0.0] - 2026-11-11

### Changed

- **Breaking:** a compaction no longer forces the zone to `heavy`. The zone reports room only, in
  the module's lines, toast, band row, status tool and snapshot; `evidence_degraded` and the
  `.compacted` marker report the compaction beside it. A reader that took a compacted session's
  `heavy` as its degraded signal reads `evidence_degraded` or the marker instead.
- After a compaction the verdict is restated once at any zone, with "compacted" beside it, such as
  `light zone (1 of 3, compacted)`, and crossings restart from that zone; the toast and band row
  show "compacted" beside any zone.
- The reader contract's marker rule changes: the marker is read beside the zone, and each consumer
  decides what it means for its own routing.
- The reader contract no longer calls the 200k row's `moderate` edge a practitioner consensus: it
  is a declared judgment default with no measured basis. Band values are unchanged.
- The options line Claude reads past `light` names `/context` for what fills the window.

## [4.0.1] - 2026-11-11

### Changed

- The setup skill points at the live setup, hooks and plugins CLI reference sections for whether Claude Code uses Node, how a hook that cannot start is treated, and what an uninstall removes. No behavior change.

## [4.0.0] - 2026-11-10

### Changed

- **Breaking:** a reader that matches the old zone words in the resolver's output, the status tool
  or the snapshot stops matching; update it to the new words.
- The context zones are renamed: `smart` is now `light`, `acceptable` is `moderate` and `dumb` is
  `heavy`, in the resolver's output, the module's lines, toasts and band row, the status tool, the
  snapshot's `zone` and `bands` keys, and telemetry. Band edges and the "(N of 3)" rank are
  unchanged.
- `zones.json` keys are renamed to `light_max_used_percentage`, `moderate_max_used_percentage`,
  `light_max_tokens` and `moderate_max_tokens`, and `actions` takes `light`, `moderate` and
  `heavy`. `/context-usage:setup apply` renames the old keys.

### Deprecated

- For this release, `zones.json` still reads the old key names and the old `actions` zone names
  as the new ones, the new name winning when both are set.

## [3.1.3] - 2026-11-09

### Changed

- The reader contract's band-provenance record cites the Claude Fable 5.2 system card, which, like the earlier cards, gives no per-length long-context scores; the shipped token bands are unchanged.

## [3.1.2] - 2026-11-09

### Changed

- Internal simplification of the shared write-snapshot helper, no behavior change.

- Internal simplification of the shared hook test sink helper, no behavior change.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [3.1.1] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

- Simplified `context-zone.sh`: the zone combination is now a max over band ranks, and its comments are shorter. The printed zone, exit code and notices are unchanged.

## [3.1.0] - 2026-11-09

### Added

- `HOOK_TELEMETRY_SINK=@harness-ops` sends the mod's `zone-crossing-inject` envelopes to the launcher harness-ops keeps in its plugin data directory, found under `CLAUDE_CONFIG_DIR` or `~/.claude`, the most recently refreshed one when several installs keep one (#14227). With no launcher installed the envelope is skipped. Any other value starting with `@` is reserved and skipped, never joined onto the project root.

### Changed

- Shared `hook-utils.sh` synced: `hook::emit_telemetry` resolves the same reserved value for `post-compact-mark`.

## [3.0.8] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [3.0.7] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [3.0.6] - 2026-11-05

### Fixed

- `/context-usage:setup check` reads this session's snapshot file with the `Read` tool, opens plugin files only by their `${CLAUDE_PLUGIN_ROOT}` paths without Glob or Grep of the plugin directory, and names the snapshot directory's permissions as the operator's next check instead of write-probing it ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [3.0.5] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [3.0.4] - 2026-11-04

### Changed

- The setup skill's eval suite moved from `skills/setup/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: four `su-*` cases converted from the four legacy cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

### Fixed

- Capture reference: hook stdin's main-session `context_tokens` on a resume, a fork or a model
  switch is recorded, and why it is no running occupancy reading. Reader contract:
  `CLAUDE_CODE_AUTO_COMPACT_WINDOW` wins only when Claude Code accepts its value, and the default
  auto-compact thresholds are cited as the section they are.

- The setup skill's `check` now says that `context_usage_hooks_enabled` off also stops the module's toasts and crossing notice, not only its lines, as `plugin.json` already said.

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

### Fixed

- `scripts/context-zone.sh` now follows a lowered auto-compact window. When the snapshot carries `bands.auto_compact_window`, the resolver scales its percentage edges by that window over `context_window_size`, as the module does, so it reports the same zone the module publishes. Without the field, the edges stay as set. The mod's TypeScript resolver reads the same field when no window is passed to it, and the shared fixture covers a lowered and a default window. The reader contract and README no longer say the shell resolver measures against the full window (#12854).

## [3.0.0] - 2026-11-03

### Changed

- Breaking: under a lowered auto-compact window, `zones.json` percentages and
  `thresholds[].at_percent` now read as percentages of that window, not of the model's window. The
  module reads the window the engine settled on (`CLAUDE_CODE_AUTO_COMPACT_WINDOW`,
  `autoCompactWindow`, or a per-model value) and, when it is smaller than the model's window,
  scales the percentage edges, the `thresholds` and the approach margin to it, so the zone no
  longer reads smart when auto-compact fires. The snapshot and the status tool publish the scaled
  edges with `bands.auto_compact_window`. Token bands are unchanged. If you pulled `zones.json`
  under a lowered window by hand, undo it: the module now scales it again.

## [2.0.1] - 2026-11-03

### Changed

- The README and the reader contract no longer restate Claude Code behavior for suggestion
  withdrawal, mod refusals, prompt-cache state, status-line wiring, the install scope default,
  compaction hooks or `${CLAUDE_PLUGIN_DATA}` resolution; each passage keeps the plugin's own
  decision and points at the live docs section with an as-of date and a recheck trigger.

## [2.0.0] - 2026-11-03

### Removed

- The plugin's `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. The mods probe moved to `scripts/check-mod-load.sh`, which reports the mods floor and how to read this session's state.

## [1.2.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [1.2.2] - 2026-11-02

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

## [1.2.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [1.2.0] - 2026-11-02

### Added

- A malformed `zones.json` (a file that does not parse, or a band shape that fails validation) now shows the person one toast naming the file and the malformed shape, once per distinct file content. Claude gets no line about it, the shipped defaults still apply, and `context_usage_toast` turns it off (#6156).

## [1.1.11] - 2026-10-31

### Fixed

- The reader contract's subagent `autoCompactWindow` row points at the sub-agents docs section that documents the field, in place of the changelog, and no longer says the surface appears only there.

## [1.1.10] - 2026-10-30

### Fixed

- The mod tests' fake file system now matches the resolved Windows path the engine passes (`D:\srv\u\...`), so they pass on Windows as well as Linux.

## [1.1.9] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [1.1.8] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.1.7] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [1.1.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [1.1.5] - 2026-10-29

### Changed

- The shared `hook-test-sink.sh` test helper reads the hook-telemetry envelope schema from `docs/contracts/hook-telemetry/`, and from `docs/conventions/hook-telemetry/` only when the new path is absent, ahead of the plugin-contracts move.

## [1.1.4] - 2026-10-28

### Changed

- **The reader contract's `/autocompact` precedence observation points at its probe cases.** The `/harness-ops:behavior-probes` `autocompact` cases rerun it and passed on Claude Code 2.1.312.

## [1.1.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [1.1.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [1.1.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [1.1.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [1.0.10] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [1.0.9] - 2026-10-26

### Changed

- The band row now starts with the plugin's name and puts the zone before the figure, `context-usage: smart 23%` (`context-usage: -` before the first response), so a row cut short by a narrow terminal still shows whose it is and the zone.

## [1.0.8] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [1.0.7] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [1.0.6] - 2026-10-20

### Fixed

- With `model_notices` on, a compacted session whose reading has no figures yet now gets a line saying the context reading is unavailable until the next API response, instead of `dumb zone (3 of 3, compacted)`. Once a response brings figures, the compacted zone line is sent as before. The status tool JSON, the band and blocking mode are unchanged.

## [1.0.5] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- The reader contract and the capture reference now cite the Desktop WSL page's "What works in a WSL session" section for the claim that plugins are unavailable in WSL sessions, with an as-of date and recheck trigger.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- A restatement after a compaction now absorbs an approach or threshold line recorded before it, so Claude no longer gets `smart zone (1 of 3), nearing acceptable` beside `dumb zone (3 of 3, compacted)`. A threshold keeps its action sentence, which the restatement does not carry.
- Operator mode: a crossing held at the end of a turn is merged into a restatement the same way before the suggestion is built, so the person is not offered both.
- A crossing toast no longer waits on the snapshot write at `session.measure`: the toast shows first, and the write still runs if the toast step fails.

## [1.0.4] - 2026-10-18

### Changed

- The reader contract now lists `DISABLE_COMPACT` as its own row, citing the env-vars page that documents it as also disabling manual `/compact`, drops the "unconfirmed by docs" note, and dates the `DISABLE_AUTO_COMPACT` manual-`/compact` sentence 2026-10-15.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [1.0.3] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [1.0.2] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Upstream specifics the docs own (the mods version floor, what turns mods off, when status-line fields are null, how Claude Code handles a bad option value, and the `disable-model-invocation` field text) are replaced by anchored pointer records dated 2026-10-11; our band edges, probe verdicts and decisions stay, and the per-length benchmark scores behind the band edges are kept as observations dated 2026-10-09. The capture-channel table's sources gain section anchors, and the table is framed as dated observations. The plugin's `check` skill takes the floor from `prerequisites.json`.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **`setup`: the `zones.json` pre-computed row no longer holds a brace group with quotes**, which
  Claude Code's shell permission check refuses
  (`Contains brace with quote character (expansion obfuscation)`). The row is now an `if` list that
  reads the file with `head -40` directly, rendering the same capped contents or the same
  `(absent)` / `(present but unreadable)` token. The `jq` and `node` probes are pre-approved in
  `allowed-tools`. Outside auto mode the skill still does not load headless: the check refuses a
  read of a file outside the session's working directories, which this row is.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [1.0.1] - 2026-10-11

### Changed

- README: states the boundary with context-budget, which answers what the context is made of.

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [1.0.0] - 2026-10-11

### Added

- The snapshot file now publishes `zone`, `evidence_degraded` and `bands` (the edges in force after `zones.json`), so a status line can show the zone without importing plugin code. The README's "Published zone for status lines" and the reader contract document the shape (#7135).

### Changed

- **Breaking:** `model_notices` replaces `zone_lines_enabled` and is off by default. Off, nothing from this plugin enters Claude's context; the toast, transcript line, band row, status tool, snapshot and PostCompact marker work as before. Set `model_notices` to `true` for the zone lines and options line; a stored `zone_lines_enabled: true` no longer applies (#7135).

### Removed

- **Breaking:** the blocking gate is gone. The `zone_hook_mode`, `zone_gate_grace_calls` and `zone_block_unattended` options are removed, a `block` action in `zones.json` reads as `none` (a `block` threshold keeps its boundary lines), and no zone denies a tool call. The status tool drops its `gate` field, `/context-usage` no longer prints a gate mode, and the `zone-gate` telemetry record is retired (#7135).

## [0.18.0] - 2026-10-11

### Changed

- Past `smart`, the zone lines Claude reads are now followed by one options line: record decisions and pending items in a durable file, then continue, `/compact`, or hand off with `/session-flow:handoff`, as Claude and the user choose. The line also says a zone never calls for terser output, fewer agents, or lower quality (#7118).

### Fixed

- Repoint documentation links whose upstream anchor or target moved, so each one lands on the section it cites again.

## [0.17.0] - 2026-10-11

### Added

- **An optional prompt-cache status-line segment.** `scripts/cache-line.mjs` reads the status line's `prompt_cache` object and prints one line: warm with the expiry clock time and lifetime, or cold with the tokens the next message re-caches, plus the hit ratio and, after a miss, its count and cause. It shows a clock time rather than a countdown because Claude Code re-runs the status line when a warm cache expires, so it needs no `refreshInterval`. It prints nothing before the first response or on a malformed object, and strips control characters from payload strings. `--after <cmd>` runs an existing status-line command on the same input first; `--wire` reads a `settings.json` and prints the `statusLine` object that adds the segment, quoting the existing command as one shell word and keeping the other keys. `/context-usage:setup apply cache-line` copies the script to `~/.claude/context-usage/cache-line.mjs`, a path that survives plugin updates, and prints the `--wire` output to paste; `check` reports a stale copy. The module is unchanged: a mod's `$.session.usage()` carries no cache expiry, so the band row would have to guess it.

### Changed

- The reader contract now points at the docs' default auto-compact thresholds in place of the "no published default" wording, and states no figure. Its tunable table adds the per-subagent `autoCompactWindow` (Claude Code 2.1.296), which the snapshot cannot see, and a dated record notes where `/autocompact` saved the window and the precedence observed on Claude Code 2.1.296, with the docs kept as the source of record.

### Removed

- **`scripts/prompt-cache-cause.py`.** Nothing called it. The cache segment prints the same `last_miss_cause.causes` names, and the reader contract's "Prompt cache" section now points at it.

### Fixed

- **The reader contract no longer describes the auto-compact window as one global setting.** Since Claude Code v2.1.288, `/autocompact` saves the window per model. The contract's tunable table stopped claiming a fixed count of surfaces, and now states our decision: the reader never resolves the window, so a per-model value it cannot see is treated like an unset one, and `zones.json` stays the correction path. A pointer record names the settings and model-config sections to read live. The README's summary of the tunables now points at that table instead of repeating the list. No behavior changed.

## [0.16.0] - 2026-10-09

### Changed

- **The 1M-window token band reads `dumb` past 500000 tokens, not 250000 ([#6644](https://github.com/melodic-software/claude-code-plugins/issues/6644)).** At 26% of a 1M window the shipped bands read `dumb (3 of 3)` and sessions stopped work on it. The `smart` edge stays at 128000. The reader contract records the new basis: Google's GraphWalks BFS figures for Opus 5.5 and Fable 5.1, and Context Arena's 8-needle MRCR, where both Claude rows first score under one half at 512K. The 200k row and the percentage bands are unchanged; `zones.json` still overrides.

### Fixed

- **Band provenance figures.** The reader contract gave Claude Sonnet 5's 8-needle MRCR as at least 0.957 through 256K; the live table reads 0.529 at 128K and 0.522 at 256K. It also said no per-length data exists for Opus 5.5, but Google publishes its GraphWalks BFS scores (90.6% up to 128K, 66.8% from 256K to 1M).

## [0.15.1] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.15.0] - 2026-10-07

### Changed

- **Every line context-usage sends Claude states facts only.** The dumb zone no longer carries a default save-state note (`zones.json` actions now default to `none` in every zone), a line with figures no longer ends "Continuing is the user's call.", a `save-state` or `handoff` action without `text` names the action instead of advising one, the blocking gate's denial no longer points at `/session-flow:handoff`, and the `status` tool's description no longer says when to call it or not to poll it. Zone computation, bands, the gate's default (advisory) and the post-compaction dumb verdict are unchanged.

### Fixed

- **The band provenance no longer claims measured per-length data for current models.** The reader contract and the 0.13.0 entry said 128K was the last length at which a current Claude model was measured strong on long-context retrieval and cited AUC figures; no per-length data is published for Opus 5.5, Sonnet 5.5 or Fable 5.1. The reader contract now gives the published figures the edges are anchored on: Context Arena 8-needle MRCR for Claude Opus 5 and Sonnet 5, and Google's GraphWalks BFS run of Fable 5.1.

## [0.14.0] - 2026-10-04

### Removed

- **`/context-usage:setup check` no longer looks for a retired statusline tee or shim.** The detector and unwire references (`skills/setup/reference/legacy-statusline-detect.md` and `unwrap-before-compose.md`), the check step that ran them, the uninstall ordering note and the evals that tested unwiring are gone, as is the README's upgrade section. Installs that still wire a tee from before 0.11.0 are no longer supported: remove the shim from your `statusLine` by hand.

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.13.5] - 2026-10-04

### Fixed

- **The resolver test's shared-fixture cases no longer depend on how fast they run ([#6214](https://github.com/melodic-software/claude-code-plugins/issues/6214)).** `context-zone.test.sh` pins the clock it lays the cases out with and the clock the resolver reads to the same instant, the one the TypeScript fixture run uses. Before, the seconds spent resolving earlier cases could carry `captured_at @now+62` and `@now-598` across their 60 s and 600 s edges on a slow runner. No change to the resolver.

## [0.13.4] - 2026-10-04

### Fixed

- **The reader contract no longer routes a session to the user-only setup skill.** When the `status` tool is present but no fresh snapshot follows a tool call, `reference/reader-contract.md` and `reference/cloud-headless-capture.md` now say to run the plugin's `check` skill for what the session can check itself and to ask the operator to run `/context-usage:setup check` for the rest, instead of invoking setup through the Skill tool, which refuses it (#5984).

## [0.13.3] - 2026-10-04

### Changed

- **The `status` tool's description says when to call it and what it returns.** It names the JSON fields, says figures come from the last API response (null before the first response and right after a compaction), says to call it when the user asks how full the context is or a decision needs exact figures, and says not to poll it, since a line arrives when the zone worsens or nears a boundary.

## [0.13.2] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.13.1] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.13.0] - 2026-10-04

### Changed

- **Tighter shipped token bands.** On a 1M-token window a session now leaves `smart` above 128,000 tokens (was 200,000) and reads `dumb` above 250,000 (was 400,000); on a 200k window `dumb` starts above 150,000 (was 160,000). Percent bands stay at 50/75 and the worse of the two still decides. The edges are judgment: no per-length long-context data is published for the current Claude models, so they are anchored on Claude Opus 5's and Sonnet 5's Context Arena MRCR scores and Google's GraphWalks run of Fable 5.1; the reader contract records the figures. Set `token_bands` in `zones.json` to keep the old edges.

## [0.12.3] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.12.2] - 2026-10-04

### Changed

- **Shorter lines to Claude.** Zone lines drop "Continuing is the user's call." unless `zone_line_data` adds a figure, and the gate denial is one short sentence with no off-switch hint: `context-usage: Write denied: dumb zone, grace budget of 20 calls spent. Reads, Bash, Skill and handoff-path writes still run; /session-flow:handoff (if installed) writes a save-point.` The README keeps the switches.
- **No smart verdict after a resume.** A resume or `/branch` restates the verdict only when it is past smart, as a reload already did.
- **Debug log mirror.** Each line sent to Claude, and each gate denial, is written as sent to the debug log.
- **Shorter status tool description.**

## [0.12.1] - 2026-10-04

### Changed

- **The reader contract states the token-shape premise as judgment.** It no longer cites the Chroma context-rot report for quality loss tracking absolute tokens rather than window fraction: the report never compares the two, and Anthropic publishes no context-quality threshold.

### Fixed

- **`/context-usage` and the status tool show the token bands that decide the zone.** Both printed only the percent bands, so on a 1M-token window a session could read `acceptable` at 22% beside "smart up to 50%": the token band (200,000 tokens there) had decided it. The reply now reads `Bands (the worse decides): smart up to 50% and 200000 tokens, acceptable up to 75% and 400000 tokens`, and the status tool's `bands` adds `smart_max_tokens` and `acceptable_max_tokens` (`null` when the token shape is not computable).

## [0.12.0] - 2026-10-04

### Added

- **A crossing reaches the person as a toast**: `smart → acceptable · continue, /compact, /clear or handoff`, shown for 4 seconds, beside one transcript line Claude does not read that ends `more: /context-usage`. The new `context_usage_toast` option (on by default) turns the toast off; the transcript line stays. Both come right after the response, tool call, prompt or status read (`/context-usage` or the status tool) that showed the crossing, so a crossing read with a turn's final answer reaches the person before the next prompt rather than after it. A turn operator mode holds gets neither: its line is offered as the prompt suggestion instead, and a crossing already shown in an unattended turn is not offered again in the next typed turn. A session whose first reading is already past smart gets only Claude's line.

### Changed

- **The band row is off by default** (`context_usage_band` now defaults to `false`), and it no longer shows the model id: it reads `ctx <n>% (<zone>)`.
- **The command is `/context-usage`, with `band on`, `band off`, and a bare `band` to toggle.** It replaces the plugin-namespaced `band show|hide` command, which never resolved. With no argument it prints the verdict and its figures, the bands, the gate mode, the band and toast state, and where `zones.json` lives. Claude reads a command's reply, so the continuation route, the docs link and the README link go to a separate transcript line Claude does not read. Its replies carry no `context-usage:` prefix of their own, since Claude Code already names the plugin before a command's reply.
- **The crossing notice row is drawn only on surfaces other than the terminal** (the Desktop app, VS Code, mobile), where a toast may not show, and it carries the plugin prefix once. Operator mode's held line still shows as one row on every surface, and is never toasted.
- **The lines Claude reads carry only the verdict**, such as `context-usage: acceptable zone (2 of 3). Continuing is the user's call.`, with `, nearing dumb` inside the approach margin. They drop the source note and the measurement-not-instruction sentence.

### Fixed

- **`/context-usage` resolves, and no longer collides with another plugin's command.** The module registered the bare name `band`, which rate-limits registers too, so only one of the two owned `/band`, and the the plugin-namespaced `band` command the 0.11.0 entry below documents never existed.
- **A crossing read while a restatement was pending is no longer dropped.** Before, the carrier merged it into the restatement, so Claude got the stale verdict (for example acceptable while the session was dumb, with no save-state note) and the person got no menu. A crossing recorded after the restatement now replaces it; a crossing or restatement recorded before it still merges into it.

## [0.11.1] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.11.0] - 2026-10-03

### Upgrading

- **Run `/context-usage:setup check` after updating, and follow the unwire steps it prints.** The statusline tee is gone, and one left wired is a second writer of the snapshot files. The check finds a tee still writing, cached versions that still carry one, and each route that reaches one (the `statusLine` command, a wrapper script, the installed shim copy). It prints the `statusLine` value with every guard shim removed and your own renderer kept byte for byte, the files to delete and the restart; it edits nothing itself. Restart sessions and lanes started before the update: they keep running what they loaded.

### Added

- **A mod (`hooks/register.tsx`) tells Claude its context zone directly**, in interactive, `-p`, `--bg` and `/loop` sessions alike, from the live session's figures. A line carries the zone word at each crossing into a worse zone, once per cycle; once at each approach margin (5 points before a boundary by default); at each `zones.json` threshold; and again after a compaction, a resume, a `/branch` or a reload. Nothing after `/clear`, and nothing to subagents. The operator gets the continuation menu as a transcript line Claude does not read and a band notice. It needs Claude Code 2.1.287 or later.
- **Where a token band decides a crossing, an approach line comes before it too**, when used tokens reach the edge minus `approach_margin` points of the window (50,000 tokens on a 1,000,000 window at the default 5). Before, approach lines came only in the percentage shape, so a large window got no warning before either crossing.
- **Options**: `zone_lines_enabled`, `zone_report_mode` (`operator` offers the line as a prompt suggestion in typed turns), `zone_line_data` (which figures a line carries), `zone_block_unattended` and `context_usage_band`. `zones.json` may set per-zone actions and text, an approach margin and extra thresholds. Control characters, newlines and Unicode line separators in that text collapse to one space, so it stays inside the one line it is carried in.
- **A band row above the prompt**, `[<model>] ctx <n>% (<zone>)`, with the plugin-namespaced `band` command to show or hide it for the session.
- **An `mcp__context-usage__status` tool** returns the session's figures, zone, compaction state, bands and gate state as JSON. A refused registration is logged once and everything else carries on.
- **The module writes the snapshot** through the shared `lib/write-snapshot.mjs`: owner-only file and directory, a lock, retried rename, the hourly 14-day prune. It checks for a write after every tool call, after each response, every 15 seconds during a turn and at session end; a changed reading is written at once, and an unchanged one at most once per 60 seconds. A reading with null figures never replaces a populated file, and the last real reading stays on disk when a session ends.
- **Hook telemetry from the module**, only on fires that act: `zone-crossing-inject` when lines are sent or a suggestion is shown (data adds `armed` and `suggested`, and has no `path`), `zone-gate` on each denial.

### Changed

- **The blocking gate moved into the module** as a tool-call deny. A turn a person typed gets the configured block; headless, loop, schedule and notification turns only the post-compaction one unless `zone_block_unattended` is `same-as-typed`. A `block` action in `zones.json` can arm it at any zone or threshold.
- **An out-of-range option no longer turns the module off.** A grace budget that is not a whole number from 0 to 999999999, or a `zone_line_data` item it does not know, reads as the default with one log line. A value of the wrong type is still refused by Claude Code.
- **A `zones.json` with only the module's keys and no band edges is no longer called malformed.** Both resolvers read it as the default bands, silently; the shared fixture holds them to the same answer.
- **`/context-usage:setup check`** reports whether the mod runs in the session, every option's effective value (all eight), the retired-tee detector's findings with the unwire steps, and snapshot freshness against the module as the writer. `apply` now writes only `zones.json`.
- **`jq` is needed only by the setup skill** (its zone report and `zones.json` merge); `node` by the PostCompact marker and the module's snapshot writes. The check skill and `prerequisites.json` say so.
- The reader contract and the capture-channel record name the module as the writer, with a structural `unknown` only where it does not run (a Desktop WSL session, mods off, the plugin not enabled), and name the writer's file modes, lock and temp files.

### Removed

- **The statusline tee, the statusline shim and the wiring compose script**, with their tests, and `setup apply`'s shim install and the printed `statusLine` edit.
- **The `zone-crossing-inject` and `zone-gate` shell hooks**, with their tests. The module sends the lines and holds the gate.
- The PostCompact marker hook no longer deletes the shell gate's `state/<session>.gate-count` file: the module keeps its grace counter in memory, so any such file an earlier version left is safe to delete.

## [0.10.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.10.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.10.2] - 2026-10-03

### Changed

- `hooks/zone-crossing-inject.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.10.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.10.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names the plugin's `check` skill and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.9.5] - 2026-10-02

### Changed

- **Shared `context-zone.sh`, `exec-bash.mjs`, `legacy-statusline-detect.md`, `unwrap-before-compose.md` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks, scripts and skills.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.
  The reader contract's wording about the resolver copy now names that generator.

## [0.9.4] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.9.3] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.9.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.9.1] - 2026-10-02

### Changed

- The zone-crossing operator menu names its options (continue, `/compact`, `/clear`, a handoff
  then `/clear`) without ranking them or saying when each fits, and drops "`/compact` as a last
  resort". It says to route the next step with `/session-flow:workflow` (if installed), and links
  [When your context fills up](https://code.claude.com/docs/en/context-window#when-your-context-fills-up)
  for an install without session-flow. The README and `reference/reader-contract.md` describe the
  menu the same way, and the contract records the fallback link with an as-of date and a recheck
  trigger.
- The shared hook helper's posture comment no longer names a fixed member count.

## [0.9.0] - 2026-10-02

### Changed

- Option titles and descriptions follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): the kill-switch title becomes the noun phrase "Zone
  and compaction hooks", "Zone hook posture" becomes "Zone hook mode", and descriptions are plain
  text that name their defaults.
- `zone_hook_mode` is a picker in `/config` (`advisory`, `blocking`). Any other value already
  behaved as `advisory`.
- `zone_gate_grace_calls` is now a `number` (default 20, 0 to 999999999) instead of a numeric
  string, so `/config` rejects a non-numeric value. `zone-gate.sh` reads it the same way: a value
  that is not 1 to 9 digits still falls back to 20.

## [0.8.6] - 2026-10-02

### Changed

- **`reader-contract.md` records its upstream dependencies as decisions plus pointers.** The
  statusline `context_window` fields, the percentage shape, the version field and the
  absolute-token degradation basis each state what the contract relies on, with a pointer to the
  docs section or the Chroma context-rot report, an as-of date and a recheck trigger, and carry
  none of the source wording. One recheck trigger covers every dated record in the file. No
  behavior or zone change.
- The reader contract's folklore-number record no longer rests on the Opus 5 guide. It points at
  the current models' context windows, with a trigger on those windows or the practitioner figure
  changing.
- The 2.1.132 token-field floor now points at the changelog entry that names the fix, instead of
  saying no upstream source names that version.

## [0.8.5] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`. The `setup` body now states
  that no argument runs the check.

## [0.8.4] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.8.3] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library, and the `zone-crossing-inject.sh` comment on the missing-`jq` notice now says it is once per session and agent (comment wording only, no behavior change).

## [0.8.2] - 2026-10-01

### Changed

- **The reader contract points at the model-config page for the default auto-compact thresholds** instead of restating them, and the README follows.

## [0.8.1] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names the plugin's `check` skill, which probes it.

## [0.8.0] - 2026-10-01

### Added

- **The plugin's `check` skill reads whether `jq` resolves for the context-usage hooks.** The skill is model-invocable, read-only and never installs. A new `prerequisites.json` declares `jq` and points at it, so `/claude-ops:prerequisites` and the per-plugin check read the same list.

## [0.7.96] - 2026-10-01

### Changed

- **`zone-crossing-inject` records one telemetry entry per fire that reaches a zone decision, with a `path` field.** `path` is `fast` (no resolver ran), `coalesced` (the last zone reused because the snapshot body matched, or only `used_percentage` moved within one shipped band with no `zones.json`) or `resolving` (the resolver ran), beside the envelope duration. The existing transition and error records carry the same field, and a fire that exits because jq is missing or the state directory cannot be created records an error with a `reason`. With no sink configured nothing extra is loaded or run.

## [0.7.95] - 2026-10-01

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.7.94] - 2026-09-30

### Fixed

- **`setup` spokes no longer name `compose-statusline-wiring.sh` and `statusline-shim.sh` through the literal plugin-root token.** The token is not substituted in a `reference/` file, so a command copied from one resolved to nothing. The paths now read `<plugin-root>/scripts/...`, and the skill gains a `## Spoke paths` section saying `<plugin-root>` is the plugin root directory.

## [0.7.93] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.7.92] - 2026-09-30

### Changed

- Test-only: the shared test helper `hooks/hook-test-sink.sh` gains the schema-driven envelope assertion `check_envelope`. No behavior change.

## [0.7.91] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.7.90] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.7.89] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.7.88] - 2026-09-29

### Fixed

- **`zone-crossing-inject` keeps the no-`hook-utils.sh` path for Windows payloads** ([#4392](https://github.com/melodic-software/claude-code-plugins/issues/4392)). The id proof rejected any header containing a backslash, and `transcript_path` and `cwd` carry escaped backslashes on Windows, so every Windows fire loaded the library. The proof now covers the session id and event name only: a backslash inside either value, or a key text that repeats inside another field, still falls back to the library.
- **`statusline-tee.sh` builds the snapshot body with `jq` when there is no clock** ([#4675](https://github.com/melodic-software/claude-code-plugins/issues/4675)). On bash below 4.2 `printf %(...)T` is missing, and the builtin reader's byte match with `jq` is proven on bash 5.x only, so those hosts skip the reader.

### Changed

- `zone-crossing-inject.sh` names its copies of the shipped band edges and the staleness window, and a test pins them to `context-zone.sh` so the two cannot drift ([#4392](https://github.com/melodic-software/claude-code-plugins/issues/4392)).
- `reference/reader-contract.md`: the prompt-cache miss cause section sits after the auto-compact caveats instead of splitting them. `CHANGELOG.md` drops the entries 0.7.82 repeated from 0.7.77 and 0.7.79.
- README Requirements and `/context-usage:setup check` declare Node.js on `PATH`, which every hook row's `node hooks/exec-bash.mjs` launcher needs. `reference/zone-crossing/PLAN.md` states that its wall-time table and realistic band exclude the launcher and records the launcher's measured start-up.

## [0.7.87] - 2026-09-28

### Changed

- hook-utils.sh: resynced from `lib/` (prerequisite notice latch).

## [0.7.86] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.7.85] - 2026-09-28

### Changed

- **`zone-crossing-inject` does not source `hook-utils.sh` on the no-crossing path** ([#4392](https://github.com/melodic-software/claude-code-plugins/issues/4392)). The session id and the event name are taken from the leading scalar strings. A backslash, a shape the scan cannot prove, a band crossing, and any emit still load the library. On this host (`spawn_probe` measurable, `bash -c :` p50 0.77 ms, n=22) the same-zone rewrite fell from 10.4 S to 2.88 S, and the script starts no child process. Crossing text is unchanged. The goal is `reference/zone-crossing/PLAN.md`.
- **A snapshot rewrite that cannot cross reuses the last zone** ([#4392](https://github.com/melodic-software/claude-code-plugins/issues/4392)). When only `captured_at` moved (still fresh), or `used_percentage` moved inside the same shipped band with every other byte unchanged and no `zones.json`, the hook reuses the word recorded in `state/<session>.inputs` and does not start the resolver. The census row `context-usage-posttoolbatch-same-zone-rewrite-spawns` fell from 7 to 3 spawns.

## [0.7.84] - 2026-09-28

### Changed

- The shared exec-form launcher copy exits 0 before spawning bash when `--require-true` or `--run-if-unset-or-true` says the hook has nothing to do ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). This plugin's hook rows pass neither flag.

## [0.7.83] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.7.82] - 2026-09-28

No plugin change in this release.

## [0.7.79] - 2026-09-28

### Changed

- **The README no longer says no auto-compact threshold is published**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  The model-config page read on 2026-09-28 still publishes about 967K tokens for a native 1M
  window. The reader contract already carried that figure. The README now points at it.

## [0.7.77] - 2026-09-28

### Added

- **`prompt-cache-cause.py` reads `prompt_cache.last_miss_cause`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The script prints the native cause names from a statusline payload (`tools_changed`, `system_prompt_changed`, `ttl_expired_5m`, `likely_server_side`, and the counts that ride with the first two). A missing object and a null cause are distinct. The tee snapshot still copies `context_window` only.

### Changed

- **1M auto-compact exception list re-fetched.** `reference/reader-contract.md` stamps the model-config default-threshold list at 2026-09-28. Opus and Fable compacting shortly before the 1M limit is that page's "about 967K tokens by default" for native 1M models.

## [0.7.75] - 2026-09-28

### Changed

- **`zone-crossing-inject` reads an oversize envelope's ids without jq when they precede the nested batch**
  ([#4392](https://github.com/melodic-software/claude-code-plugins/issues/4392)).
  The unchanged-input skip already exits through builtins once it has a session id. A payload over 64KiB used to start `jq` to get that id even when the snapshot had not moved. The hook now cuts a leading scalar object and parses it with the builtin parser. Ids after `tool_calls` still use the here-string `jq`. A rewritten snapshot still resolves, and crossing output is unchanged.

## [0.7.74] - 2026-09-28

### Changed

- hook-utils.sh: `hook::shell_c_operand` reads a `wsl` / `wsl.exe` command word as a child shell. It hands back the command line wsl runs inside the Linux distribution (`hook::wsl_operand`), read the way wsl's own `WslClient.cpp` reads it: for the default shell, the remaining words rebuilt with the MSVCRT quoting Git Bash uses for a Windows command line; after `-e`, `--exec` or `--shell-type none`, re-quoted argv. A leading distro GUID and `~` are stripped, and wsl's `-d`, `-u`, `--cd`, `--distribution-id`, `--shell-type` and `--parent-console` operands are stepped over. A hook that re-parses a `sh -c` operand now reads past a `wsl` prefix too ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)).

## [0.7.73] - 2026-09-27

### Changed

- **Statusline tee: an unchanged render starts no process, a writing render one.** The tee started
  about 14 processes on every render (`date`, `jq`, `mkdir`, `chmod`, a `find` retention sweep, a
  temp-write subshell, a second `date`, a second `jq`, `mv`). Now:
  - A built-in reader takes `session_id`, `version` and `context_window` from the payload, byte for
    byte what `jq -c` printed. A payload it cannot prove (over 64 KiB, an escape in those fields, a
    number jq versions spell differently) still goes to `jq`.
  - A render whose snapshot body matches this session's last write, made less than 60 seconds
    earlier (`CG_TEE_NOCHANGE_FLOOR`), writes nothing. A per-session `.<session>.json.last` record
    holds that body; a target replaced since that write is rewritten.
  - Timestamps and the future-timestamp ceiling come from `printf '%(...)T'`, and the no-regression
    guard reads the target's `captured_at` with a builtin `read`.
  - `mkdir` and `chmod` run only when the directory is missing, and the 14-day prune (which now
    also reaps last-write records) runs at most once an hour behind `.prune-stamp`, re-asserting
    the owner-only directory mode.
  - The temp file is written without a subshell, so it takes the inherited umask inside the
    owner-only directory.
  Snapshot content and the reader contract are unchanged, except that `captured_at` can trail the
  latest render by up to the 60-second floor. Below bash 4.2 every render still writes and prunes.
  Measured on Linux with `strace`: 16 processes per render before, 2 after on an unchanged render
  and 3 on a changed one, counting the wrapped statusline and its pipe (#4675).
- **Statusline shim: runs the installed tee, not the first equal-mtime copy.** The shim picked the
  newest tee by mtime, and plugin cache copies can carry equal mtimes, so the first glob match won:
  a verifier traced 0.7.38 running while 0.7.54 was installed. With two or more live candidates it
  now ranks the version directory `installed_plugins.json` names first, then compares dotted-number
  version names by value, then keeps the mtime order for any other pair. The same rule as the
  rate-limits shim; still builtins only and never writes. Shim revision 4; re-run
  `/context-usage:setup apply` to refresh the installed copy (#4675).

## [0.7.72] - 2026-09-27

### Changed

- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

## [0.7.71] - 2026-09-24

### Changed

- hooks.json: the PostToolBatch and UserPromptSubmit rows run `exec bash "${CLAUDE_PLUGIN_ROOT}"/hooks/zone-crossing-inject.sh` instead of `bash ...`, so a `sh -c` wrapper replaces itself with bash instead of forking it: one process fewer per call where Claude Code runs the row through `sh` (Linux, macOS). Under a bash wrapper nothing changes.
- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- zone-crossing-inject.sh: the zone resolver is started only when the session's context snapshot is readable. Without one the resolver answered `unknown` at that same check, so the hook's output is unchanged and a second bash is not started.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- zone-crossing-inject.sh: exits before sourcing its libraries when `~/.claude/context-usage/context` does not exist and jq is on `PATH`. Without that directory there is no snapshot and no compaction marker, so the hook could only reach `unknown`, which is silent and writes nothing; that is every fire on a machine without the context-usage status line.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.7.70] - 2026-09-24

### Fixed

- `hooks/zone-gate.test.sh` feeds a here-string instead of a pipe wherever the subject exits before reading stdin: the kill switch and zone-gate's advisory mode. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). `scripts/statusline-shim.test.sh` (`run_env`) feeds the shim from a payload file instead, since a here-string appends a trailing newline the byte-transparency assertions must not see. Test only; nothing the plugin ships changes.

## [0.7.69] - 2026-09-24

### Changed

- Hook registrations run `hooks/zone-gate.sh`, `hooks/zone-crossing-inject.sh` and
  `hooks/post-compact-mark.sh` through `bash` with `"shell": "bash"`, the #4421 shape, so each fire
  no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before bash. Hook behavior is
  unchanged (#4442).
- `zone-crossing-inject.sh` and `post-compact-mark.sh` read the `context_usage_hooks_enabled` switch
  before they source `hook-utils.sh`, as `zone-gate.sh` already did, so a disabled hook exits
  without parsing the library. Enabled behavior is unchanged.

## [0.7.68] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.7.67] - 2026-09-23

### Changed

- The reader contract's auto-compaction exceptions match the current model-config page: Opus 4.8
  and later compact at 200K only on a 200K window, and native-1M models (Sonnet 5, Fable, Opus 4.7
  and later on the Anthropic API) compact at about 967K. Re-verified 2026-09-23.

## [0.7.66] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.7.65]

### Changed

- hooks: `zone-crossing-inject.sh` skips the zone resolver when nothing it reads has moved. A `$STATE_DIR/$SESSION.seen` mark, stamped with a redirection and compared with `-nt` (both builtins), records the inputs behind the last COMPLETED resolve; when the snapshot, `zones.json` and the compaction marker are all no newer than it, the fire exits before starting a process. The mark moves only after the markers persist, so a resolver failure, an `unknown` reading and a failed marker write are each retried. The envelope parse now uses `hook::jq_fields`' builtin parser on a payload within its proof ceiling and keeps the single here-string `jq` above it, because the helper's oversize fallback reads through a process substitution and costs four process creations against that `jq`'s two. Process creations under a Windows job object (5 reps, identical across reps; the subject's own floor is 3): small envelope, first fire 11 → 9, repeat with nothing moved 9 → **3**, snapshot rewritten 9 → 7; 150 KB batch payload, 11 → 11, 9 → **5**, 9 → 9. No cell is worse than before. Median wall for the small repeat fire, on a host whose timings are bimodal, 1,448 ms → 237 ms. The one failure mode: a snapshot written DURING a resolve is marked as seen, so its crossing waits for the next statusline render, since the window is the resolve rather than an mtime tick, and a missed crossing is late, never lost, because skipping only ever chooses silence. Crossing messages are byte-identical, asserted against a control session driven through the same zone sequence with no skipped fire. The per-batch budgets the contract test pins move with the paths: the steady fire now spawns nothing (0 commands, 0 process creations, 1 program launch) and a resolving fire spawns the resolver alone (1 command, 2 process creations, 3 program launches).
- hooks: the same skip also requires EXISTENCE parity, not mtimes alone. The mark carries one line recording whether `zones.json` and the compaction marker existed behind the last completed resolve, read back with the `read` builtin, and the skip is taken only when the three `-nt` tests are false and those flags still match; a mark with no readable line never takes it. `-nt` cannot see a removal, so deleting an override or the compaction marker previously read as nothing having moved and left the stale zone in place until an unrelated snapshot write. Both process budgets are unchanged.

## [0.7.64]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.7.63]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.7.62]

### Changed

- The context-usage statusline, compose-wiring, and context-zone test suites route repeated invocations through their existing run helpers, and the registered rate-limits and plugin-quality twins of the two canonical suites carry the same change.

## [0.7.61]

### Changed

- hooks: zone-crossing-inject.sh reads its zone and armed markers through one read_marker helper, post-compact-mark.sh collapses its three-arm marker rename into one guarded mv with a single cleanup, and zone-gate.sh drops a redundant empty-target test from the handoff exemption. Process budgets unchanged. No behavior change.

## [0.7.60]

### Changed

- compose-statusline-wiring.sh reuses its shim-prefix recognizer when peeling a prefix and returns its syntax and shell tests directly; the compose, context-zone and statusline test suites read fixture files without a cat fork and share the mv shim builder; rate-limits's statusline-tee.sh resolves the tee enablement verdict once instead of in three branches. Synced copies refreshed. No behavior change.

## [0.7.59]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.7.58]

### Fixed

- **The dated statusline measurement in `skills/setup/SKILL.md` now carries a recheck trigger.** The 2026-08-21 measurement that a configured `statusLine` is never invoked on the web or under `claude -p` stated a claim, a probe, and a date but no event that obliges re-deriving it. It now fires on a release note or the statusline docs describing a statusline running without a terminal interface, or on a re-measurement observing a configured `statusLine` being invoked. The measurement and its date are unchanged, and the INFO classification it supports is untouched.

## [0.7.57]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.7.56]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, the reader contract, the cloud and headless capture reference, the setup
  skill body, and the legacy-statusline classification) are rewritten as a comma, a period, a colon
  where a definition or list follows, or a restructured sentence. No zone band, threshold, token
  shape, version floor, capture channel, or hook wiring changed.
- **The eleven phrases `zones-inline-drift.test.sh` pins in the reader contract are byte-identical.**
  That suite grep-pins the band thresholds, both token-band rows, the token-sum expression,
  `cli_version`, the `2.1.132` floor, the zone vocabulary, and the compacted-transcript suffix. Each
  was grepped before its surrounding line was touched, every dash sat outside the pinned span, and
  the suite reports PASS=11 FAIL=0.
- **`skills/setup/reference/legacy-statusline-detect.md` is the canonical copy of a synced cluster.**
  Only this copy was edited; `plugins/rate-limits`'s carrier was brought back into line with
  `scripts/sync-legacy-statusline-detect.sh`, and `--check` reports the copies matching.
- **Reflexive `load-bearing` and `seam` become the concrete thing each stood for**, including in
  three released entries that used the words to describe their own diffs.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.7.49]`, `[0.7.41]`, `[0.7.34]`, `[0.7.17]`, `[0.7.16]`, `[0.7.15]`, `[0.7.14]`, `[0.7.13]`,
  `[0.7.3]`, `[0.7.2]`, `[0.7.1]`, `[0.7.0]`, `[0.6.6]`, `[0.6.4]`, `[0.6.3]`, `[0.6.2]`,
  `[0.6.1]`, `[0.6.0]`, `[0.5.3]`, `[0.5.2]`, `[0.5.0]`, `[0.4.9]`, `[0.4.8]`, `[0.4.7]`,
  `[0.4.6]`, `[0.4.5]`, `[0.4.4]`, `[0.4.3]`, `[0.4.2]`, `[0.4.0]`, `[0.3.0]`, `[0.2.0]`, and
  `[0.1.0]`. Wording only; every entry's facts are unchanged, verified by a case-insensitive
  word-level diff against the fork point: the only tokens that leave the file are the `seam` and
  `load-bearing` replacements named above.

## [0.7.55]

### Changed

- **Vendored `hook-utils.sh` refresh.** The shared library gained one exit arm
  (`hook::finish`) and one ceiling-bounded parent walk (`hook::walk_up_to`),
  and retired seven value-printing helpers whose whole body called their
  caller-writes-to-a-variable twin, so each call site stops paying a subshell
  fork for a value the shell already has. This plugin's own hooks are
  unchanged; the version moves so consumers receive the library.

## [0.7.54]

### Fixed

- `scripts/compose-statusline-wiring.sh` wraps a renderer whose first word is a shell keyword
  (`! false`, `[[ -f file ]]`) in `sh -c`, matching builtins. Both keyword renderers are also
  covered by the idempotency table, so a re-run cannot stack a second adapter. Synced to
  rate-limits.

## [0.7.53]

### Fixed

- `scripts/compose-statusline-wiring.sh` treats unquoted POSIX grouping operators `(` and `)` as top-level control operators, so a renderer such as `(printf hi)` is wrapped in `sh -c` instead of being emitted as ARGV words the outer shell rejects. Synced to rate-limits.

## [0.7.52]

### Changed

- reference, setup: dated records for the statusline disable gates and the Windows PowerShell routing note, with the two copies pointing at the record (prompt-audit follow-up F6)

## [0.7.51]

### Changed

- setup: adds `scripts/compose-statusline-wiring.sh`, the statusline peel-and-wrap transform as a script, with the escape round trip and the re-compose idempotency assertion inside it and a 69-case test beside it; byte-identical with rate-limits and registered in the cross-plugin source registry (prompt-audit follow-up F15)
- setup: `reference/unwrap-before-compose.md` shrinks to that script's argument and exit-code contract, its invocation, and the three judgments it leaves to the skill; `reference/statusline-edit.md` and step 7 of `check` call it instead of composing the edit by hand (prompt-audit follow-up F15)
- setup evals: the seven cases that checked the peel and wrap arithmetic now check that the skill invokes the script and reports its result, keeping their ids and names (prompt-audit follow-up F15)
- setup: the `check` action's jq, installed-shim-versus-shipped-source, and `zones.json` probes move into a `## Pre-computed context` block that runs them at load time; the body reads those values instead of issuing three Bash calls, and eval 1 asserts that (prompt-audit follow-up F17)
- setup: `shell: bash` is declared in the frontmatter, so the injected probes never fall through to the PowerShell tool on a host without Git Bash (prompt-audit follow-up F17)
- reader-contract: the Consumers entry for `plugin-quality` states what its `zones-inline-drift.test.sh` lane checks today, the synced `context-zone.sh` copy and the skill body's evidence-degraded marker path against this contract, with byte-identity of the copy named as the separate `sync-context-zone.sh --check` gate (prompt-audit follow-up F19)
- reference/reader-contract.md: adds a recheck trigger governing every dated stamp in the file, naming the statusline stdin schema, the auto-compact trigger, the four tunable surfaces, and the skills substitution table (prompt-audit follow-up F2)
- reference/cloud-headless-capture.md: states the cloud and headless statusline measurements as current fact instead of narrating them as a correction to an earlier revision of the file (prompt-audit follow-up F2)
- reference/reader-contract.md: drops two restatements of the bands' declared-judgment-default status, which the "Band provenance" section already owns (prompt-audit follow-up F2)
- reference/reader-contract.md: widens that recheck trigger to the two remaining claim classes, the published 1M-window behavior statements and the cloud and headless finding, so every dated stamp in the file is named by one (prompt-audit follow-up F2)

## [0.7.50]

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

## [0.7.49]

### Fixed

- **`cg::read_payload_to` can no longer silently write to its own local instead of
  the caller's variable.** `printf -v "$__cg_dest"` resolves the destination name
  against the function's own scope, so a caller passing `input` or `chunk` had its
  variable left unset while the function still returned 0. Those are the two names
  this function used for its accumulator and read block, and the two a new caller
  reaches for first. Success with no value and no error, which is the failure mode
  that hides. No call site hit it (`zone-crossing-inject.sh` passes `INPUT`, the
  wrapper passes `__cg_buf`), but the header invites new callers to adopt the
  `_to` form, so the hazard was in front of the next caller rather than behind
  this one. The internal locals are now `__cg_input` / `__cg_chunk`, the same
  prefix convention `lib/hook-utils.sh` uses for `__hu_`. Because a prefix
  reserves a namespace rather than abolishing the hazard, the three names that
  are still internal (`__cg_dest`, `__cg_input`, `__cg_chunk`) are now refused
  loudly with rc 2 and a stderr line instead of failing silently. `__cg_buf`
  stays usable, since the printing wrapper passes it. `zone-crossing-inject.test.sh`
  pins both halves: five caller-chosen names fill correctly, three reserved names
  are refused, and the wrapper still returns the payload. The test fails five ways
  against the pre-fix reader.

### Changed

- **zone-crossing hook and zone resolver: 8 process creations per fire down to 3, with no change
  to what runs.** The plugin's own accounting reported a 3-process steady fire, but it counted
  commands in command position, which counts invocations rather than processes. Bash elides the
  extra fork inside `$(...)` only when the command carries no redirection of its own, so a
  `2>/dev/null`, a `<<<`, or a pipeline written inside a substitution forks twice for one program;
  a fork that never execs never reaches a command position, so the old count could not see it.
  Under `strace -f` the fire was creating 8 processes. Every redirection on this path moved onto an
  enclosing `{ ...; }` group, and the stdin payload is now assigned in-process instead of captured
  through a command substitution. Program launches are unchanged at four: the same `jq`, `bash` and
  `jq` still run over the same inputs. Affects `hooks/zone-crossing-inject.sh`, `hooks/payload.sh`
  and `scripts/context-zone.sh`. Two hooks benefit: the zone-crossing hook itself, on both its
  `PostToolBatch` and its `UserPromptSubmit` route, and the `PreToolUse` zone gate
  (`hooks/zone-gate.sh`), which calls the same resolver and so inherits its share. The
  `PostCompact` marker does **not**: `hooks/post-compact-mark.sh` never calls the resolver, and it
  still reads its payload through `cg::read_payload` inside a command substitution, so its process
  count is unchanged. No decision, emitted text, exit code or state file changes.
  ([#3520](https://github.com/melodic-software/claude-code-plugins/issues/3520))
- **The payload pass reads its input from a here-string, which spills to a temp file above 64KiB.**
  Replacing `printf '%s' "$INPUT" | jq` with `jq` fed by `<<<"$INPUT"` is what removes two of the
  eight process creations, but `<<<` is not a pipe: bash 5.1+ delivers a here-string through the
  pipe buffer only while it fits, and at or above 64KiB writes it to `/tmp/sh-thd.*` instead
  (measured: 60,000 bytes stays in the pipe, 65,536 opens the file). The old pipeline never touched
  disk at any size. Output is byte-identical, but a `PostToolBatch` payload carrying every
  serialized tool result routinely clears 64KiB, so large fires now write and read a temp file.
  This is a real cost on the target platform, whose Defender real-time protection scans temp-file
  writes. The trade is one guaranteed process creation per fire against disk I/O on the oversized
  fires only. Recorded in the README's hook-cost accounting.
- **`payload.sh` grows `cg::read_payload_to`.** Assigns the drained payload to a caller-named
  variable via `printf -v` rather than printing it for the caller to capture, which cost a
  subshell per fire to move a string between two copies of the same shell. `cg::read_payload`
  stays for existing callers and delegates to the new form, so there is one drain loop.

### Added

- **A process-creation budget in the contract test, asserted under `strace`.** `strace -f` counts
  `clone`/`fork`/`vfork` on the steady non-crossing path and pins it at exactly 3, with the program
  launches pinned at 4 so a fork saving cannot be confused with work removed. The pre-existing
  command-position budget stays; it cannot see these forks, which is how the regression went
  unnoticed. Skipped where `strace` is unavailable.
- **Redirection-placement behavior tests.** A malformed `zones.json` drives the resolver's only
  stderr path on this hook's route and pins that the notice reaches neither of the hook's streams,
  that stdout stays one parseable JSON document, and that the shipped default bands still resolve
  and inject; an unparsable payload pins that the payload pass's nonzero status still propagates
  out of its new enclosing group rather than being absorbed by it.

## [0.7.48]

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

## [0.7.47]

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

## [0.7.46]

### Changed

- **Synced `hooks/hook-utils.sh`.** `hook::buffer_stdin_to` captures the
  hook payload in-process (no command-substitution subshell) and can fuse
  the JSON completeness check with field extraction so a caller that was
  about to run `jq` twice spends one process. This plugin's own hook
  behavior is unchanged.

## [0.7.45]

### Changed

- **`hooks/zone-gate.sh` exits on the default advisory posture before sourcing
  `hook-utils.sh`.** The gate is inert unless `zone_hook_mode` is `blocking`;
  parsing the shared library to discover that was the entire cost of the
  default path. The MODE predicate is inlined above every `source`, the same
  shape as the kill-switch hoist, because the library IS the cost.
  Spawn census stays at **0** PATH-visible execs. `bash -x` sources of
  `hook-utils.sh`: **1 → 0**. Wall clock on this measurable Linux host (spawn
  floor 0.5 ms, spread 1.78×, n=20 after 2 warmup): p50 4.8 → 1.4 ms, p95
  5.0 → 1.5 ms. Blocking mode is unchanged: it still sources the library after
  the MODE check.

## [0.7.44]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered payload onto
  every envelope this plugin's hooks emit, each only when present as a plain
  id, so the claude-ops per-session report lists these hooks with no change
  to the hooks themselves (#3758). `schema_version` reads `1.1`; no hook
  behavior changes.

## [0.7.43]

### Changed

- **reader-contract: states the current contract, not how it got here.** Drops the issue-number
  provenance pointer, the three-release chronology behind the hysteresis rule, the editor's note
  about a withdrawn citation, and the sourcing blockquote written as a diff against the doc's own
  earlier text; merges the two auto-compaction-threshold paragraphs into one current statement;
  states the `trigger` rule without its roadmap apparatus; replaces the v1-schema framing with
  "percentage-only file"; lowercases all-caps emphasis.
- **setup: drops archaeology and one duplicated branch.** Removes the machine-scope bespoke
  rationale, the incident narrative behind the compose rules, and the owner-approval note on
  print-only wiring; states the stale-snapshot FAIL branch once instead of three times; cites the
  hook-config-delivery convention by its published URL so an installed plugin can resolve it;
  lowercases all-caps emphasis.
- **setup references.** `legacy-statusline-detect.md` and `unwrap-before-compose.md` drop the sync
  script and registry paths from their headers, since CI enforces the byte-identity;
  `statusline-edit.md` states the compose failure mode rather than the run that produced it.
- The percentage vocabulary retires when no shipped consumer inlines the percentage floor any
  longer; back-compat alone never makes the second vocabulary permanent.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.42]

### Changed

- **`zone-crossing-inject.sh` no longer rewrites a state marker that already
  holds the value.** The hook fires once per `UserPromptSubmit` and once per
  `PostToolBatch`, so a three-batch turn that stayed in one zone fired four
  times and rewrote both `.zone` and `.armed` four times to the values they
  already held. Each marker is now written only when its on-disk value differs
  from the new one. The comparison uses the raw `.armed` read, not the value
  seeded from `.zone` when `.armed` is absent, so a missing marker still
  latches on the first fire. Write ordering, the fail-open posture, and the
  `.zone` rollback on a failed `.armed` write are unchanged; the rollback now
  fires only when this call was the one that moved `.zone`. No change to when
  the notice is emitted: the armed-rank gate already suppressed the extra
  fires, so this removes wasted I/O rather than duplicate injection. A new
  contract-test case pins the skip by marker mtime, with a positive control
  that a mismatched marker is still rewritten; it fails against the previous
  hook on exactly the two skip assertions.
- **`hooks.json` carries a top-level `description`.** A documented field the
  plugin omitted. The four `timeout: 60` values are unchanged: the 0.4.8 entry
  and the README size that cap from a 22.0 s measurement on Windows 11 / Git
  Bash with Defender real-time protection, and nothing here re-measured that
  profile.

## [0.7.41]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution,
  because GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.7.40]

### Changed

- **`zone-gate.sh` reads its kill switch before sourcing the library.** It read
  `context_usage_hooks_enabled` through `hook::check_enabled`, a function that
  exists only once `hook-utils.sh` is sourced, so a DISABLED gate parsed the
  whole 2,684-line library before finding out it had nothing to do. The gate
  runs as its own process, so the hoist recovers the full ~3.5 ms of a disabled
  gate's ~5.3 ms on the reference host. The predicate is inlined with the same
  semantics as `hook::is_enabled`, pinned by the new fleet gate
  `scripts/check-killswitch-hoist.sh`. Behavior of an ENABLED gate is
  unchanged; `hooks/hooks.json` is untouched. (#3719)

## [0.7.39]

### Changed

- **The blocking gate's deny reason now names `/session-flow:handoff` and nothing else.** The
  routing clause used to close by offering a second, free-hand route: a resume file the model
  composes itself, at any path containing 'handoff'. That licensed a hand-written save-point at
  exactly the moment the session is least able to write one well. The clause now reads "run
  /session-flow:handoff (if installed) via the Skill tool; the save-point it writes is exempt from
  this gate". The `*handoff*` path-exemption LOGIC is untouched, and the gap that leaves is
  recorded rather than closed: a consumer without `session-flow` installed is offered no free-hand
  route in the reason text, while a hand-written file whose path contains `handoff` still passes
  the gate. Reason text only, no behavior change; a new `zone-gate.test.sh` assertion pins the
  deny reason against the old clause returning.

## [0.7.38]

### Changed

- **`zone-crossing-inject.sh` spends three fewer subshells per fire.** `rank` and
  `unrank` printed their result, so each of the three call sites paid a
  command-substitution subshell; they now set `REPLY` and the callers read it,
  with `unrank` hoisted out of an `elif` condition. Measured with `strace`, not
  asserted: forks drop from 11 to 8 on the steady path and 24 to 21 on a
  crossing, with an identical exec census. Behavior proven byte-identical over
  1,152 payload cases, 576 failure-path cases and 144 telemetry cases, repeated
  under bash 4.3 and 5.2. The hazards the conversion introduces, a clobber
  between call and use and an accidental `local`, are both caught by the suite.
- **Smaller tidyings.** `zone-gate.sh` drops a `shopt -u nocasematch` that sat
  immediately before an unconditional exit; `zone-gate.test.sh` reshapes an array
  so its expansion is never empty, which errors under `set -u` on bash below 4.4;
  `statusline-tee.sh` renames an unused loop variable and drops the pragma that
  had suppressed a finding for it. Comment passes across five files trade history
  narration for the present-tense mechanism, keeping every measured budget.

## [0.7.37]

### Changed

- **The statusline-tee cancellation cases park their `mv` shim for two seconds
  instead of ten.** Bash defers the TERM trap until the foreground `mv`
  returns, so the shim's own sleep was the floor for both cancellation cases
  and the suite spent most of its wall time waiting on a delay that proved
  nothing. Two seconds exercises the same cancellation window behind the same
  readiness marker. Test-side only; no hook, script or shipped behavior
  changes.

## [0.7.36]

### Changed

- **README carries the hook budget accounting rows.** The 0.7.34 process counts for the
  PostToolBatch, PreToolUse, PostCompact rows and the zone resolver, and the kept 60-second timeout
  rationale, now sit under Requirements, per the hook-budget convention's rule 1. Documentation
  only.

## [0.7.35]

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

## [0.7.34]

### Changed

- **The zone-crossing hook's steady PostToolBatch path drops from 11 processes to 2.** PostToolBatch
  fires once per tool batch, so every process `zone-crossing-inject.sh` started was paid on the
  critical path of every batch. Removed: three `dirname` calls (two sources plus the resolver path),
  replaced by `${BASH_SOURCE[0]%/*}` with dirname's own `.` answer for a slash-free invocation; a
  second `jq`, by reading `hook_event_name` and `session_id` in one pass instead of one call each;
  `tr -cd '[:lower:]' | head -c 16` on both state markers, replaced by `$(<file)` plus parameter
  expansion that keeps the `[:lower:]` class so the result stays locale-independent; and the
  per-batch `mkdir -p` on the state directory, behind a `-d` guard so it is paid once per session.
  Measured on Windows 11 under Git Bash, 12 trials against a `bash -c :` floor: 18.9
  spawn-equivalents to 10.8. The accounting table is in the plugin README.
- **`zone-gate.sh` spawns nothing in the default advisory posture.** Its two `dirname` calls were
  its entire cost there, since the gate exists only in blocking mode and otherwise starts, sources
  and exits. 2.5 spawn-equivalents to 1.4.
- **The PostCompact marker drops from 9 processes to 4.** Two `dirname` calls went the same way;
  `date -u` became printf's `%()T` format, the idiom the shared telemetry helper already uses, for
  an identical string and no process; and the `mkdir` and the blocking-mode counter `rm` are behind
  existence guards, both no-ops on the steady path. The prune, the atomic rename and the permission
  repair on the shared contract directory stay: PostCompact fires once per compaction, not per tool
  batch.
- **The zone resolver drops from six processes to one.** `scripts/context-zone.sh` is the band
  authority the hooks call once per resolve, so its cost lands on the PostToolBatch path too. It
  spent one `jq` for the snapshot, two `date` for the staleness arithmetic, and three `awk` for the
  two band comparisons and the version gate. The band resolution now runs ahead of the snapshot
  pass and the resolved bands are handed to that one `jq` as data, so the comparisons happen where
  the snapshot is already parsed; the two `zones.json` passes became one over the same file, still
  validating the percentage and token shapes independently and still emitting their own separate
  notices; and `date -u +%s` became printf's `%()T`. A `zones.json` override costs exactly one
  additional `jq`. Measured with old and new interleaved in one loop against the same floor: 9.5
  spawn-equivalents to 2.3.
- **The resolver's `captured_at` gate keeps its strictness on purpose.** jq's `fromdateiso8601`
  NORMALIZES a structurally well-formed but calendar-invalid timestamp instead of refusing it, so
  February 30th would have become March 2nd and second 60 would have rolled into the next minute.
  That would have quietly widened the staleness gate the strict format test exists to hold. The
  parsed epoch is formatted back and required to equal the input byte for byte, which restores
  `date -u -d`'s answer on every value in that class.
- **What did not change: any decision, any emitted text, any state file.** An eleven-scenario
  capture covering both events, both crossing directions, hostile and absent session ids and an
  empty payload diffs byte-identical on stdout, exit code and every state file. For the resolver, a
  differential harness compares the old and new implementation over 103 inputs on stdout, stderr
  and exit code: both band shapes at every boundary, the window-class selection, the plausibility
  guard, the version gate either side of 2.1.132, the combination rule, the staleness window either
  side, the whole calendar-invalid `captured_at` class, all four trust gates, and every
  `zones.json` variant including both malformed-notice paths. Zero differences across three runs.
  A whole steady PostToolBatch fire is now 3 processes, down from 15.
- **The resolver still runs as its own process rather than being sourced.** It is a documented
  interface that `zone-gate.sh` and its test suite invoke as an executable, and it signals through
  `exit`. Making it sourceable would change a public interface to save one process, and it is the only
  structural cut left on this path.
- **The `%()T` clock keeps `date` as its fallback on a shell without it.** printf's `%()T`
  conversion arrived in bash 4.2, and stock macOS ships 3.2, which this plugin supports. There the
  builtin fails and binds nothing, so without a fallback every resolve answered `unknown`, which
  silently disabled both the zone-crossing notice and the blocking gate, and the PostCompact marker
  recorded an empty `compacted_at`. Both sites now try the builtin first and run the exact `date`
  invocation they replaced only when it fails. On 4.2 and later the fallback is never reached, so
  the process budgets above stand; both suites emulate the 3.2 printf with an exported shim and
  assert by trace that `date` runs exactly once there.
- **The state-marker reads are silent again when the file vanishes between the `-r` test and the
  read.** `$(<file)` had lost the `2>/dev/null` the `tr` pipeline carried, so bash's own "No such
  file" reached the hook's stderr in that window. The redirect now sits on a brace group around the
  read. It cannot sit inside the substitution: a second redirection there turns the fast-path read
  into a null command, and the marker would read as empty on every fire.

### Added

- **`zone-crossing-inject.test.sh` asserts the per-batch process budget by trace.** Reading the code
  cannot prove it: `dirname`, `tr`, `head` and a per-field `jq` each look like one harmless call at
  the call site and only add up in a trace. The new cases assert exact counts rather than absence,
  so a regression back to a second `jq` fails a test instead of quietly slowing every tool batch.
- **`context-zone.test.sh` asserts the per-resolve process budget the same way.** A zero-config
  resolve must spawn exactly one process and exactly one `jq`, with no `date` and no `awk`; a
  `zones.json` override must cost exactly one more `jq`, pinning the single-pass read so a future
  change cannot quietly go back to one pass per shape.

## [0.7.33]

### Changed

- **The two advisory zone-crossing rows stay at their 60-second timeout; the cap was evaluated
  and kept.** A 15-second cap on both `zone-crossing-inject.sh` registrations (PostToolBatch and
  UserPromptSubmit) was proposed on the grounds that they sit on the prompt path and are advisory.
  It was rejected in review. The 0.4.8 measurement stands: on Windows 11 / Git Bash with Defender
  real-time protection enabled, this script reached 22.0 s on a small UserPromptSubmit payload, and
  nothing in this change re-measured it. A timeout only caps a hook that has already stalled and
  saves nothing on a normal fire, so a lower cap buys no latency on the median path. On the
  measured profile it would instead cancel the hook on essentially every fire, which drops the
  advisory always rather than only when the hook is stuck. Both rows keep 60 until a re-measurement
  on that profile shows headroom. A hook blocked on stdin is bounded separately by
  `cg::read_payload` in `hooks/payload.sh`, which reads to EOF under a 5-second `read -t` and which
  both rows already use. All four rows in `hooks/hooks.json` remain at 60. No script changed.

## [0.7.32]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.7.31]

### Changed

- **setup: extract unwrap-before-compose to a synced spoke.** Peel rules and the
  shell-syntax guard move to `reference/unwrap-before-compose.md`, canonical here
  and synced into rate-limits so the twins cannot drift on quoting-as-trigger
  again.

## [0.7.30]

### Changed

- setup's legacy-statusline detection (shim-revision ladder, legacy version-pinned wiring) moves to the shared synced spoke reference/legacy-statusline-detect.md, canonical here, with a machine-scope bespoke rationale (customization-consistency Phase 2c)

## [0.7.29]

### Changed

- **`reference/cloud-headless-capture.md` gains an observable recheck trigger.** Its verdicts are
  probe results with a date, and a negative finding stops being evidence the moment the surface it
  probed changes, but nothing said what that change would look like. The file now names it: Claude
  Code documenting or shipping a channel that could carry per-session occupancy to a local writer (a
  hook payload with context or token counts, a settings key or environment variable exposing
  occupancy, a CLI flag or MCP surface reporting it), or a change to whether a configured
  `statusLine` runs in cloud and headless sessions. Additive only; the verdict paragraph is
  byte-identical to its prior form.

## [0.7.28]

### Fixed

- **`statusline-tee.sh` no longer leaks temp files when the process dies mid-write.** The tee had
  no traps, and its snapshot prune deliberately excluded `.tmp.*` names, so a SIGKILL or crash
  between temp write and rename left the temp file behind forever. Ported the sibling
  rate-limits tee's proven pattern: a reclaim function wired to EXIT/TERM/INT/HUP traps
  (signal traps exit so EXIT stays the single reclaim path) plus an age-filtered orphan sweep for
  the SIGKILL case, glob-guarded so a clean directory spawns no processes. The suite's old case
  that pinned the leak now asserts reclamation, with a fresh in-flight temp asserted untouched,
  and a new case proves the trap reclaims when the tee is terminated mid-window. Suite grows from
  47 to 49 checks, all passing.

## [0.7.27]

### Changed

- **Vendored `hook-utils.sh` gained `hook::repo_relative_path`.** The shared lib
  now owns the repo-relative path computation twelve sibling hooks had each
  hand-copied, together with the absolute-path degrade only four of those twelve
  copies carried (#1133). This plugin's hooks do not call it; the copy is bumped
  because `scripts/sync-hook-utils.sh` keeps every carrying plugin
  byte-identical.

## [0.7.26]

### Changed

- **Grammar repaired where the em-dash purge left a sentence broken.** `skills/setup/SKILL.md`. The #2891 substitution replaced a dash without restructuring the sentence, leaving a verbless fragment or a comma splice. Wording only; no rule changed.
- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.7.25]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.7.24]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.7.23]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Consumers`, below
  the section that already documents configuration. The generated table itself is unchanged; only
  its placement moved. Docs-hygiene sweep, L8-write-for-humans.
- **The statusline-cost sentence parses on the first read.** Its parenthetical put a period after a
  two-word fragment. Docs-hygiene sweep, L8-write-for-humans.

## [0.7.22]

### Changed

- **`setup` split against the progressive-disclosure audit.** The statusline-editing procedure,
  180 lines that only a consumer actually wiring a statusline needs, moved to
  `reference/statusline-edit.md`. The body keeps what every invocation needs and points at the
  spoke with the condition that sends a reader there. No content was dropped.

## [0.7.21]

### Changed

- **Instruction-surface de-slop (#2891, context-usage cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.7.20]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.7.19]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.7.18]

### Fixed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.7.17]

### Added

- **The cloud/headless capture verdict is now a shipped reference, and `unknown` there is documented
  as structural (#2957).** The snapshot rides the statusline tee, so a session that never runs a
  statusline has no instrument at all, which is cloud and headless sessions by default. Measured in
  a live Claude Code on the web container on 2026-08-21: no `statusLine` in any settings scope, no
  `<session_id>.json` snapshot, and `context-zone.sh` answering `unknown`. Measured from the other
  side the same day, so the cloud finding is not an inference: a `statusLine` written into the live
  cloud session's own user settings, with `refreshInterval: 2` and a probe that logs every
  invocation, was **never invoked once** over ~7 minutes, and the identical wiring under a scratch
  `HOME` exercised with `claude -p` behaved the same. One correction to the reported symptom, and it
  is the finding the rest rests on: `~/.claude/context-usage/` *does* exist there, created by the
  `PostCompact` hook. Plugin hooks run fine in cloud, only the statusline writer is silent, which is
  why hook stdin was the first channel checked. New `reference/cloud-headless-capture.md` records
  the writer-side channel inventory: every channel checked with its live URL and the date read (all
  2026-08-21), what each does and does not carry, and what would have to change upstream. **Verdict:
  no documented channel other than the status line delivers per-session context-window occupancy to
  a local writer.** Hook stdin carries `session_id`, `prompt_id`, `transcript_path`, `cwd`,
  `permission_mode`, `effort`, `hook_event_name` and event-specific fields, and no context, token,
  usage, or window field on any event, **except `PostToolUse` on the `Agent` tool, whose
  `tool_response` carries `totalTokens` and a `usage` breakdown for the *subagent's* final API
  request, and nothing about the main session's window.** Also rejected with the reason recorded:
  `subagentStatusLine` (subagent rows only, and itself a status-line surface), non-interactive
  JSON/stream output (per-invocation and after the fact), the OpenTelemetry token *metric* (a
  cumulative counter, no occupancy gauge), the OpenTelemetry `claude_code.api_request` *event*, and
  the session transcript. The last two are the near-misses and each gets its own section rather than
  a table cell, because each really does carry live per-session occupancy. The `api_request` event
  carries `input_tokens`, `output_tokens`, `cache_read_tokens`, `cache_creation_tokens`,
  `query_source` and `event.sequence` with `session.id` on by default. Those are the same three
  input addends the statusline page gives as the `used_percentage` formula, but the event carries no
  `context_window_size` and no percentage, and the resolver needs a denominator: measured, a
  snapshot with mapped `current_usage`, both token totals and a `cli_version` but no
  `context_window_size` resolves `unknown`, while adding one to the identical file resolves
  `acceptable`. It also has no local sink (`prometheus` is metrics-only, `console` writes to Claude
  Code's own stdout, and Claude Code strips `OTEL_*` from every subprocess including hooks), so
  nothing hook-local can consume it. The transcript is reachable from every hook through the
  documented `transcript_path` and carries exactly the right numbers, and the rejection no longer
  rests on "a reader would break on a release": a shape-validating reader degrades to writing
  nothing, which is `unknown`, the same fail-open posture this contract mandates everywhere else. It
  is declined instead on two grounds: silent semantic drift, where a field keeps its name, type and
  magnitude while ceasing to mean full-context occupancy and no shape check detects it, and an
  unbounded re-verification obligation against a format its own docs call internal and unsupported.

### Changed

- **`reference/reader-contract.md` tells consumers how to report a missing instrument (#2957).** A
  new cloud-and-headless section states that `unknown` in a session that never runs a statusline is
  structural and permanent, to be reported as "no instrument in this environment" and never as a
  defect or a broken install; that no zone may be synthesized from another source, naming each
  reachable near-substitute and the thing it requires the reader to invent or trust; and that
  `unknown` carries no direction, so a fork or handoff trigger in such a session must come from
  somewhere else and must not be presented as instrument-backed. It also gives the discriminator the
  previous text lacked: structural absence and a broken install both print `unknown`, and only the
  writer side separates them. Read `statusLine` from every scope that can carry it, **managed
  settings included**, and treat a configured `statusLine` whose status line is *disabled* **or
  whose environment is terminal-less** as structural too. Claude Code turns the status line off
  entirely under a managed `disableAllHooks` or an untrusted folder, and under
  `allowManagedHooksOnly` narrowing it runs a managed value if one is deployed and otherwise
  skips yours without warning. That state reads as a broken install unless it is checked
  first, and its remediation is policy or trust, never wiring. A configured, not-disabled
  `statusLine` in a cloud or headless session is the same structural class: the command exists
  and is still never invoked, which is the case this release measured.
- **`/context-usage:setup` `check` stops prescribing a remediation that cannot work, and stops
  contradicting itself when one would (#2957).** Terminal-less detection is orthogonal to all
  four wiring states, not nested under "no `statusLine` configured": a correctly-wired shim in
  a cloud or headless session is INFO (structural) rather than PASS-then-FAIL, and step 7 does
  not print wiring those branches already forbade. The matching snapshot-absent **or stale**
  branch is gated on the same condition rather than on the bare absence of a `statusLine`: it
  reports structural absence only where step 3 took the terminal-less exception, and otherwise
  reports the ordinary not-yet-wired state and points at the wiring step 3 just printed.
  Previously the two steps could print wiring and then say nothing was broken, in the same
  report, on the single most common state the check exists to diagnose. `check` also reads
  managed settings as a `statusLine` scope, reports a policy- or trust-disabled status line as
  INFO rather than letting it fall through to the wiring-defect FAIL, and routes a managed
  effective `statusLine` to the policy administrator instead of printing an operator edit for
  that file.

## [0.7.16]

### Added

- **The auto-compact configuration surfaces and their interplay with zones are now documented
  (#2995).** `reference/reader-contract.md` said no auto-compaction threshold is documented and
  stopped there, which left readers with the impression that the trigger is entirely opaque. The
  *default* is unpublished, but the trigger is operator-tunable, and none of the surfaces that tune
  it appeared anywhere in the plugin. The contract now names all four: `autoCompactWindow`
  (`settings.json`, 100,000–1,000,000 tokens, no numeric default), `CLAUDE_CODE_AUTO_COMPACT_WINDOW`
  (environment, highest precedence, plain integer only), `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`
  (percentage of the window, lower-only), and `autoCompactEnabled` / `DISABLE_AUTO_COMPACT`. All
  four were verified 2026-08-17 against two independent pools (the official settings reference and
  the shipped binary's schema strings) and re-verified 2026-08-19 against the live settings,
  env-vars, and model-config pages. Added with them: the **bands-below-the-trigger** rule and its
  rationale (a firing means the boundary decision was reached too late), the explicit position that
  auto-compact nonetheless stays *enabled* as a last-resort safety net because unattended sessions
  have no human at the boundary, and the vendored Boris §64 rot figure recorded as a named
  practitioner anchor carrying its Opus 5 amendment, never as an adopted number. The README points
  at the contract for all of it. Documentation only; no behavior change.
- **The trigger comparison is stated in the percentage shape, not occupancy.** The contract already
  forbids equating its two zone shapes without normalizing; the new guidance now honors that rule
  explicitly. A configured auto-compact window is a fill threshold in the percentage shape's
  input-token accounting, not the token shape's occupancy, so the worked example normalizes: a
  400,000-token window on a 1M-class model puts the trigger at 40% of the full window, inside the
  shipped `smart` band, meaning auto-compact fires while every zone still reads green. Records the
  docs' own consequence with it: `used_percentage` always measures against the model's **full**
  context window, so a lowered auto-compact window stops being visible in the percentage at all.

### Changed

- **The "no documented threshold" paragraph carries a dated refinement.** Upstream is now more
  specific than the "when approaching context limits" phrasing the paragraph quotes: with no window
  configured, compaction fires at the model's context limit, with enumerated exceptions that fire
  earlier (cloud sessions, 200K-boundary model/configuration combinations, unrecognized model IDs,
  and Sonnet 5 at "about 967K tokens by default" on its 1M window). That Sonnet 5 figure is the one
  published number in the set; at ~97% of the window it sits well above the shipped `dumb` band, so
  it is recorded as context rather than as a reason to move the bands. A percentage default is
  implied by `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` but still unpublished as a number, so the conclusion
  is unchanged and the bands stay declared judgment defaults, while the trigger is now documented as
  model- and environment-dependent, which is why no single band set is correct everywhere. Verified
  2026-08-19.
- **The evidence-degraded marker's `trigger` field now has consumer guidance.** The field's values
  were documented; what a consumer should *do* with them was not. The contract now states that
  consumers deliberately do not differentiate on `trigger` (evidence degradation is
  trigger-independent) and records the track-on-event condition under which that stance would be
  revisited, with the recorded field as its observable.

## [0.7.15]

### Fixed

- **`reference/reader-contract.md` described pre-0.5.0 advisory injection (#2973).** The
  zone-crossing hooks section still called the injection "a minimal generic continuation tree plus a
  presence-gated pointer to `session-flow:workflow`'s router", as one undifferentiated block. That
  was the shape before the 0.5.0 audience split moved the menu off the model channel. The reference
  therefore misdescribed shipped behavior to every reader of the contract. It now states what each
  channel carries: `additionalContext` gets the determination plus the counter-steer, and the
  durable-note addendum in `dumb`; `systemMessage` gets the same crossing plus the continuation menu
  and the router pointer. It also states that neither the menu nor the pointer ever reaches the
  model channel, and gives the I23 rationale for the split. Verified against
  `hooks/zone-crossing-inject.sh`'s actual emission rather than its header summary. Documentation
  only; no behavior change.

## [0.7.14]

### Changed

- **Both zone-crossing message channels compressed** (owner report: the operator message was
  overly verbose). The operator `systemMessage` drops from 908 to 460 characters, measured with
  `LC_ALL=C.UTF-8 wc -m` on the template literal before interpolation, trailing newline excluded.
  The locale matters: these strings carry multibyte punctuation (`→`, `—`), so `wc -m` without a
  UTF-8 locale silently counts bytes and reads 914 → 470 instead. The shape:
  menu-first, one clause per option, keeping the four continuation options, the `zones.json`
  tunability pointer, the `/session-flow:workflow` router, the test-pinned "yours to choose"
  ownership phrase, and the "(if installed)" hedges. Option 3 also keeps a terse manual
  alternative, "or a hand-written resume note", because context-usage installs standalone: a
  menu whose only durable-state path names an absent plugin leaves such an install with no
  actionable option at exactly the moment state must survive. That clause is now **contract-pinned
  by its own assertion** rather than left to the menu check: naming `/session-flow:handoff` and
  offering something a solo install can act on are different properties, and the menu assertion
  passes on a menu that has become unactionable. This clause was dropped once with the whole suite
  still green, which is the case for the separate pin. Dropped: the snapshot-contract
  provenance parenthetical and the vendor-variance hedge. The model-channel `additionalContext`
  gets the matching conservative trim
  (737 → 552 characters, or 973 → 733 with the dumb-zone addendum appended, same measurement):
  all four semantics survive verbatim where the contract test pins them, namely
  measurement-not-instruction, "Do not volunteer", "operator's call", and the dumb-zone
  durable-notes rider, and the "crossed from the `<previous>`" phrasing stays for the
  partial-write recovery assertion. The evidence-degraded label shortens to
  "dumb (evidence-degraded: this session was compacted)". No behavior change; the two-channel
  contract (menu to operator only, counter-steer to model only) is untouched and the full test
  suite passes unchanged.

## [0.7.13]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.7.12]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.7.11]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.7.10]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.7.9]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.7.8]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.7.7]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.7.6]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.7.5]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.7.4]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.7.3]

### Fixed

- **The 0.7.1/0.7.2 collision is now on the record, and one claim that was never executed is
  withdrawn (#2355).** Two PRs fixed the same defect in parallel and both landed: #2344 shipped
  **0.7.1**, re-arming on a **dwell** (three consecutive strictly-better observations), and #2345
  shipped **0.7.2**, re-arming on a **return to `smart`**, replacing the dwell implementation
  wholesale. The behavior on `main` is 0.7.2's and it is tested, but the record of the swap was
  lost in the collision, so this release repairs the record. Documentation and tests only: **no
  behavior change**, and nothing here alters what the suite demands of the hook's logic.

  - **`reference/reader-contract.md` credited the wrong version.** It read "the marker decays only
    when the session returns to `smart` (**since 0.7.1**)". The return-to-`smart` rule is **0.7.2**;
    0.7.1 is the dwell. The sentence was written while the change was still numbered 0.7.1 and the
    reference did not move with the bump. Corrected, and it now names the dwell it replaced.

  - **0.7.2's entry argued only against 0.7.0 and never against the 0.7.1 it superseded, and two
    of its claims are false relative to the version it actually followed.** It was written with
    0.7.0 as the parent, so "the sole behavioral delta is `acceptable → smart` re-arming" and
    "every 0.7.0 assertion still passes unmodified" were verified against 0.7.0 and quietly became
    misleading when 0.7.1 landed first: against 0.7.1's dwell the delta is the whole re-arm rule and
    **13 assertions of this suite differ**, measured against `f57fb788`. Both are scoped in an
    erratum on that entry rather than rewritten. The underlying difference matters and is not
    stylistic: under a three-observation dwell, `acceptable → smart → acceptable`, a genuine
    recovery observed **once**, does not re-inject, which is the exact sequence 0.7.2 exists to
    make re-inject. A dwell wide enough to absorb a band-edge flap cannot also honor a
    single-observation recovery; 0.7.2 chose the recovery and accepted the residual flap at the
    `smart`/`acceptable` edge. That trade is now stated where the two versions meet.

  - **An unverified comparative is withdrawn.** 0.7.2's residual paragraph said the edge cadence was
    "the pre-0.7.0 cadence at that one boundary, and no worse". 0.6.6's hook was never run to
    measure that, so the comparative was reasoned rather than executed, and it is retracted here
    rather than left standing. What replaces it is measured: the cadence is **one announcement per
    down-up cycle**, now pinned by assertions (a second recovery buys a second announcement and no
    more), so "bounded rather than runaway" no longer rests on reading the code.

  - **Cross-version state compatibility is pinned.** 0.7.1 wrote `.armed` with TWO fields
    (`<zone> <streak>`, e.g. `dumb 0`); 0.7.2 writes one word and reads with `tr -cd '[:lower:]'`,
    which strips the digit and the separator. A session that started under 0.7.1 and continued under
    0.7.2 therefore reads back correctly and stays suppressed rather than re-announcing a zone it
    has already reported. That held by construction and now holds by assertion, with no migration
    step, exactly as with the 0.6.6 → 0.7.0 legacy-state seed.

## [0.7.2]

**Erratum (0.7.3):** three corrections, and the first two turn on *which version this entry was
written against*. It was authored with **0.7.0** as the parent; by the time it merged the parent was
**0.7.1's dwell**, and two of its sentences are true only of the former:

- "the sole behavioral delta is `acceptable → smart` re-arming": true against 0.7.0. Against
  0.7.1 the delta is the entire re-arm rule.
- "Every 0.7.0 assertion … still passes unmodified against the new rule": true, and still true, of
  0.7.0's assertions. It is not a statement about 0.7.1: this suite reports **13 failures** against
  0.7.1's hook (measured against `f57fb788`; the run is in #2364).

Third, the residual paragraph's "(the pre-0.7.0 cadence at that one boundary, and no worse)" was
never executed against 0.6.6 and is **withdrawn**; the measured statement is one announcement per
down-up cycle, now pinned by tests. The rest of this entry stands as written and is tested against
the code on `main`: the property, the residual itself, the corrected mechanism, and the
write-ordering fix.

### Fixed

- **`zone-crossing-inject`: the armed rank now decays on a return to `smart` rather than after a
  fixed two-rank improvement, because only `dumb` could ever satisfy a two-rank improvement
  (#2343).** 0.7.0 shipped the hysteresis this plugin needed and then applied it with a rule the
  ladder cannot express. Ranks are `smart`=0, `acceptable`=1, `dumb`=2, so from an armed rank of
  `acceptable` the largest available improvement is ONE rank and `armed_rank - new_rank >= 2` is
  **unsatisfiable**. A session that armed at `acceptable` could therefore never re-arm: it could
  recover fully to `smart` and relapse to `acceptable` any number of times and stay silent for the
  rest of its life, unless it first escalated all the way to `dumb`. That is #2220 inverted rather
  than fixed. The flapping session 0.7.0 set out to quiet became a session that never speaks on
  the middle band, and `acceptable → smart → acceptable` was silent while the structurally
  identical `dumb → smart → dumb` re-injected, as 0.7.0's own test proved.

  **The corrected mechanism: a target on the ladder, not a distance along it.** The armed rank now
  decays when, and only when, the session returns to the BEST band, `smart`. Every band can reach
  it, so the rule fires uniformly; a fixed delta cannot, on a scale three ranks wide. Raising the
  constant to one rank was the tempting over-correction and is exactly #2220 again, since
  `dumb → acceptable → dumb` would re-arm on edge noise.

  **The property this guarantees**, stated so it can be falsified: within one arming cycle each zone
  is announced at most once, and only a return to `smart` opens a new cycle. A genuine recovery
  followed by a relapse therefore re-injects **exactly once for the band it relapses into, from any
  armed band**, and a flap that never reaches `smart` stays silent however long it oscillates. The
  `dumb`-band behavior is bit-for-bit what 0.7.0 shipped: the old predicate was satisfiable only at
  `armed=dumb, new=smart`, which the new rule also admits, so the sole behavioral delta is
  `acceptable → smart` re-arming. Every 0.7.0 assertion still passes unmodified against the new
  rule, alongside a new `acceptable → smart → acceptable` session that fails against 0.7.0. Those
  assertions cover the flap, the `dumb → smart → dumb` recovery, and the legacy-state seed.

  **The residual, stated rather than papered over**: at the `smart`/`acceptable` edge a flap and a
  full recovery are the SAME observation, because `smart` is both the far side of that boundary and
  the bottom of the ladder, so a session oscillating there re-announces `acceptable` once per
  down-up cycle (the pre-0.7.0 cadence at that one boundary, and no worse). Rank granularity cannot
  separate the two: this hook sees one word per observation and never the occupancy behind it,
  because band logic lives in `scripts/context-zone.sh` and only there. Closing it needs either a
  numeric deadband below the band edge or a dwell requirement on the improved reading, and a dwell
  wide enough to absorb the flap would also silence the single-observation recovery this fix exists
  to restore.

- **`zone-crossing-inject`: the emit gate no longer advances when its companion write fails, so a
  warning that was never reported cannot be lost (#2343).** 0.7.0 wrote the `.armed` gate FIRST, on
  the reasoning that a partial write should leave behind the marker that suppresses. That reasoning
  was wrong: suppression is not the safe side when the notice being suppressed was never delivered.
  With `.armed` written first, a failed `.zone` write (a transient FS error, or a directory
  occupying the path) exited without emitting while leaving the gate advanced, and after recovery
  the next identical observation was suppressed by `new_rank > armed_rank`, permanently losing the
  first warning of that zone. The order is now label first, gate second, with the label rolled back
  best-effort if the gate write fails; either failure leaves the gate unmoved, so the session is
  still owed its injection and the next observation issues it. Fail-open-silently and the
  `status=error` telemetry are unchanged; the telemetry payload gains a `marker` field naming which
  write failed. 0.7.0's persistence test created exactly this partial-write state and never retried
  after clearing the obstruction, so it passed while the defect stood. It now retries, on both
  markers.

## [0.7.1]

### Fixed

- **The 0.7.0 re-arm rule permanently silenced the middle band; it now decays on a DWELL rather than
  a rank distance (#2220).** `REARM_MARGIN=2` is satisfiable only from `dumb`: the largest
  improvement available from `acceptable` is one rank, so `armed_rank - new_rank >= 2` could never
  hold there. A session that armed at `acceptable` could never decay again. A full recovery to
  `smart` followed by a relapse stayed silent for the rest of the session, however many times it
  happened, unless the session first escalated all the way to `dumb`. Reproduced against the shipped
  hook side by side with the structurally identical `dumb` sequence, which did re-inject:

  ```text
  acceptable -> INJECTED   armed=acceptable        dumb  -> INJECTED   armed=dumb
  smart      -> silent     armed=acceptable        smart -> silent     armed=smart
  acceptable -> silent     armed=acceptable        dumb  -> INJECTED   armed=dumb
  smart      -> silent     armed=acceptable
  acceptable -> silent     armed=acceptable
  ```

  This was **0.7.0's own defect inverted**, never re-inject instead of always re-inject, so the
  fix is not a smaller constant: a delta of 1 simply restores the flap 0.7.0 set out to remove. The
  rule now counts **time instead of distance**. Any observation strictly better than the armed rank
  extends a streak, returning to the armed rank breaks it, and **three consecutive better
  observations** decay the armed rank. A streak is expressible from every rung of a three-rung
  ladder while a two-rank drop is not, so every band now behaves identically: an unsustained dip
  never re-arms, and a sustained one always does, from `acceptable` exactly as from `dumb`.

  The dwell is a declared judgment default on the same footing as the bands themselves
  (`reference/reader-contract.md` records their provenance); nothing here is doc- or
  benchmark-derived. A band-edge oscillation resolves within a single observation as one batch's
  results land and are released, so one better observation is precisely what noise looks like; three
  span more than a full PostToolBatch/UserPromptSubmit cycle, which a session alternating across the
  edge turn by turn never accumulates.

- **The armed gate no longer advances on a turn that emitted nothing, which could lose a warning
  permanently.** 0.7.0 wrote the markers gate-first, on the reasoning that a stale gate merely
  withholds a repeat. That was backwards. If `.armed` landed and the companion `.zone` write then
  failed (a transient full or read-only filesystem, or a directory occupying the path), the hook
  exited without emitting while leaving the gate advanced, so once the filesystem recovered, the
  next identical observation was no longer worse than the armed rank and the **first** warning was
  never delivered at all. Losing the first warning is strictly worse than the repeat the ordering
  was protecting against.

  `.zone` is now written first and `.armed` installed afterwards, all-or-nothing: if either step
  fails the gate is left exactly where it was and the same observation is free to emit on a later
  call. `.armed` is installed by **rename** rather than written in place, because `>` truncates
  before it writes, and a failure partway through would otherwise leave an empty marker, which
  parses as no marker, which seeds from a `.zone` already updated to the current zone, suppressing
  the very warning the ordering exists to protect.

### Changed

- **A transition into a zone BETTER than the worst already reported is now silent.** 0.7.0 still
  injected on `dumb` → `smart` → `acceptable`, because a single `smart` observation re-armed the
  ladder outright and `acceptable` was then worse than the armed `smart`. Under the dwell it is
  silent: one observation is not a sustained improvement, so the armed rank is still `dumb` and
  `acceptable` is not worse than `dumb`. The operator has already been told this session reached
  `dumb`; announcing a better zone afterwards is the noise #2220 is about. The pre-existing test
  that asserted the old behavior was updated rather than deleted, and says so at its site.

### Notes

- **Erratum, not a rewrite: the 0.7.0 entry below keeps the wording it shipped with.** Its
  description of the re-arm rule ("an improvement of at least **two ranks**") is accurate about what
  0.7.0 did; what it does not say is that the rule was unsatisfiable from `acceptable`. The claim it
  makes about `dumb → acceptable → dumb` injecting once remains true. Read it as superseded by this
  entry rather than as wrong (`docs/conventions/upstream-drift/README.md` §Adopters: history is
  never rewritten).
- **The test gap that allowed this is closed at the same time.** 0.7.0's suite exercised only
  `dumb → smart → dumb`, which the rank-delta rule happened to get right; the
  `acceptable → smart → acceptable` path, the one it got permanently wrong, had no case. Case 4d
  now covers that band's flap and its sustained-recovery half on a session of its own. The
  persistence test likewise now clears the obstruction and re-runs the identical observation, which
  is what makes it discriminating; previously it stopped at "it stayed silent", a state a gate that
  had advanced would also have passed.
- `.armed` now holds `"<zone-word> <streak>"` and is parsed field-wise, with both fields validated
  against their own vocabulary so a truncated or hand-edited marker falls back to seeding rather
  than silently disarming the gate. A 0.7.0 marker holds a bare zone word: the streak parses as 0,
  which is exactly the right starting point, so no migration step and no state-format version are
  needed.
- No blocking behavior, no permission, no new hook registration, and no external read or write
  changes; the plugin's trust surface is untouched.

## [0.7.0]

### Changed

- **`zone-crossing-inject`: the injection gate is now the worst zone this session has already
  REPORTED, not the zone it last SAW. Zone bands had no hysteresis, so a session flapping across a
  boundary re-injected on every crossing (#2220).** The bands are hard thresholds and occupancy does
  not climb monotonically: tool results land and are released, so a session sitting near a boundary
  crosses it repeatedly. The old latch compared each observation against the last-seen zone and
  persisted state in both directions, which made every re-crossing a fresh transition: the ~1KB
  (~250 token) guidance block re-emitted each time, with an *improvement* of any size silently
  re-arming the injection and nothing counting or capping the flap.

  A second per-session marker (`<session>.armed`) now holds the worst zone already reported, and the
  emit gate compares against it. It decays only on an improvement of at least **two ranks**, the
  full width of the `smart`/`acceptable`/`dumb` ladder. The margin is a declared judgment default on
  exactly the same footing as the bands themselves (`reference/reader-contract.md` records their
  provenance); nothing here is doc- or benchmark-derived, and the reasoning is stated rather than
  asserted: a one-rank dip at a band edge is the oscillation described above and says nothing new,
  while `dumb → smart` cannot be edge noise. A `/clear` needs no margin. It starts a new session
  id, hence a fresh state file and a fresh baseline.

  Net effect: a zone is announced at most once per session unless the session genuinely recovers,
  after which the ladder re-arms and the next worsening is reported normally. `dumb → acceptable →
  dumb` now injects **once**; `dumb → smart → dumb` still injects **twice**. Both are pinned by
  tests, on separate sessions so the two paths cannot share state.

  A sibling file rather than a second line in the existing one: the state reader is `tr -cd
  '[:lower:]'`, which strips the newline, so two lines would fuse into `dumbacceptable` and rank as
  `smart`. Sessions already running when this version lands have a `.zone` file and no `.armed`
  file; the armed rank seeds from the last-seen zone, so the first call after the upgrade decides
  exactly as 0.6.6 would have and latches from there, with no migration step and no state-format
  version. The armed marker is written **first** of the two, so a partial write failure can never
  leave the gate open against a marker that already moved.

  **Not the recurring 10s-timeout defect, and not a duplicate of it.** That one
  (`20260730-182801-context-usage-zone-crossing-hook-times-out-100-percent`) was four `hooks.json`
  registrations declaring `timeout: 10` against measured 10.6–21.4s runtimes, so the hook **died
  rather than ran**; it was fixed in 0.4.8 via PR #2001 by raising all four to 60. This release is
  about how often the hook injects **when it does run**. A triager reaching for that item should
  stop here.

  Deliberately preserved, because they do real work and are easy to refactor away: the two-channel
  split with the continuation menu kept out of model context, the hook's refusal to claim an
  operator is present, the inert default posture, the worsening-only latch itself, and
  `zone-gate.sh`'s structural no-deadlock exemptions. No blocking behavior, no permission, and no
  external read or write changes; the plugin's trust surface is untouched.

## [0.6.6]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN, giving one
  visible skip notice per session and then exit 0, which is the correct posture for every hook in
  this plugin, so **nothing in this plugin's behavior changes**. What is new is
  `hook::require_jq_blocking`, a second named function that denies the tool call instead, for the
  narrow class of guards whose job is blocking an irreversible operation (today only two, both in
  `guardrails`). A sibling function rather than a parameter, because a flag's omitted value would
  default to fail-open and a guard whose flag someone forgot would then fail open *silently*, the
  exact defect #2146 reports, reintroduced at the API. The two postures are now argued together in
  one block above both functions, which is what #2146 asked for: previously each call site asserted
  a posture in a comment and nothing where the decision is made explained it. Synced from
  `lib/hook-utils.sh`.

## [0.6.5]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.6.4]

### Fixed

- **A cited plugins-reference section had been renamed upstream.** `scripts/statusline-shim.sh`
  attributed the 14-day orphaned-cache-directory grace period to a section called "Plugin cache and
  file access". That section is now titled **"Plugin caching and file resolution"**, and the cache
  root it documents is `~/.claude/plugins/cache`. The behavior cited is unchanged and still stated
  verbatim; only the section title a reader would search for had moved, which is exactly the kind of
  silent rot that makes a citation unfollowable. The comment now names the current title and records
  the former one so the rename is traceable.

- **The 2.1.132 token-semantics floor no longer has an upstream source, and the reader contract now
  says so.** `reference/reader-contract.md` quoted the statusline page as stating "Before v2.1.132
  these were cumulative session totals". Re-checked 2026-08-10 against the complete raw page
  (`https://code.claude.com/docs/en/statusline.md`, not a summarized fetch): that sentence is gone,
  and with it the version number. What the page still states is only the present-tense semantics the
  floor depends on: "Token counts currently in the context window, from the most recent API
  response" and "**Combined totals** (`total_input_tokens`, `total_output_tokens`): tokens currently
  in the context window". The dead quote is removed and replaced with an explicit sourcing-status
  note; `statusline-tee.sh` carries the same note at its `cli_version` comment. **The floor itself is
  unchanged**: `TOKEN_SEMANTICS_MIN_VERSION` still gates the token shape at `>= 2.1.132`, and no
  behavior, test, or zone result moves. Dropping it could only widen which payloads the token shape
  trusts, and the misfire it prevents (a pre-2.1.132 cumulative 170k reading as a plausible current
  occupancy) is silent, so it stays as a deliberate conservative lower bound. Re-source it before any
  change that relaxes it.

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each claim below was
  re-checked against the complete raw markdown source of the page it cites, and confirmed by a
  verbatim quote before its stamp was refreshed.

  - `hooks/post-compact-mark.sh`: "PostCompact hooks have no decision control", still stated
    verbatim, which is what makes the hook side-effect-only.
  - `scripts/statusline-shim.sh`: the 14-day orphaned-version-directory grace period, quoted
    verbatim from the plugins reference.
  - `scripts/statusline-tee.sh`: the statusline payload's top-level `version` field carrying the
    Claude Code version.
  - `reference/reader-contract.md`: the `context_window` field list, `current_usage` being null
    before the first API call and again immediately after `/compact`, `used_percentage` /
    `remaining_percentage` being nullable early in a session, and the `${CLAUDE_SESSION_ID}`
    substitution in the skills reference's substitution table. Also the auto-compaction negative:
    no numeric threshold is published anywhere, and `costs` still says only that auto-compaction
    "summarizes conversation history when approaching context limits", a negative that is
    trustworthy here because the check ran against complete pages rather than truncated fetches.

## [0.6.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value (#2122).**
  0.6.1 stopped a NUL from failing the helper's cardinality check, by stripping every NUL out of
  each value. That keeps the helper working, but stripping also silently rewrites the value:
  `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow verdict therefore
  cannot tell a clean payload from one that carried a NUL, and matches against a token the payload
  never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global, set on
  EVERY call including every failure path, so such a caller can fail closed on its own terms. It is
  computed from the values as the payload carried them, BEFORE the strip; strip first and the flag
  would read "0" on every payload. Values themselves are unchanged, still stripped, so a scanning
  caller still sees everything after the NUL. This plugin's own hooks do not consult the new global,
  so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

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
  legitimately encode one, as a `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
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

## [0.5.3]

### Fixed

- **`setup check` FAILs a pre-revision-3 installed shim instead of reporting INFO.** The rule
  already described the defect accurately, that a copy predating `# shim-revision: 3` picks the
  newest tee by mtime alone and keeps teeing from an UNINSTALLED plugin for the whole orphan window,
  but still classified it INFO because the statusline keeps rendering. Rendering is not the property
  that matters; what the operator is running has a behavior defect, and INFO files it under a
  heading operators are told they can defer. Classification now turns on the installed revision: `>=
  3` stays INFO, below 3 or unmarked is FAIL.

  **Existing installs need one `apply`.** The statusline runs the durable copy at
  `bin/statusline-shim.sh` in the plugin's runtime directory, which a plugin update never overwrites, so an
  operator who ran `apply` before revision 3 shipped keeps running the old shim until they re-run
  it. Uninstalling first is the trap worth naming: the setup skill goes with the plugin while the
  stale shim stays behind, leaving no in-product path to the remediation. Kept in step with the
  identical `rate-limits` change (#1866). The two shims are a deliberate byte-identical
  cluster, so their setup contracts must not drift apart.

## [0.5.2]

### Fixed

- **The statusline shell-syntax guard no longer counts quoting as a trigger, so an operator's own
  `sh -c '<command>'` renderer stops being wrapped in a second one.** 0.4.4 stopped the unwrap rules
  from PEELING an `sh -c` the operator wrote themselves. The guard that decides whether to EMIT an
  adapter still listed bare quoting among the syntax needing one, so the preserved renderer reached
  it, matched on its own quote characters, and was printed back as
  `sh -c 'sh -c '\''ulimit -n'\'''`, one more shell on every refresh, exactly the compounding the
  peel rule exists to prevent. A faithful reading of the guard failed this skill's own eval 9.

  Quoting was never a valid trigger *for the reason the guard gave*. The `statusLine` `command`
  field "runs in a shell" (<https://code.claude.com/docs/en/statusline>, fetched 2026-08-07), so
  that shell consumes the quotes and hands words to `statusline-shim.sh`, which `exec`s them
  unchanged. A quoted argument already survives the plain wrapped form intact, and so does an
  operator's `sh -c '<string>'`, where `sh` is the executable and `-c` and the carried string are
  two ordinary ARGV words. The trigger is now the syntax no ARGV word can express, meaning an
  inline env assignment, a pipe, `&&`, `||`, `;`, a trailing `&`, or a redirection, and only where
  it stands UNQUOTED at the top level, so syntax sealed inside a quoted argument no longer counts
  either.

  **Quoting was, however, doing one job by accident, and that job is now done on purpose.** A
  renderer whose command word is a shell BUILTIN, such as `ulimit '-n'`, which exists as no
  executable at all, needs a shell for reasons that have nothing to do with syntax, and it was
  reaching the adapter only because its quotes tripped the old trigger. Removing quoting with no
  replacement would have sent it to `exec ulimit -n` and exit 127 on every refresh. So the guard
  gains a second, independent trigger: the command word does not resolve as an executable (`type -P`
  finds nothing while `type -t` reports `builtin`, `function`, or `alias`). Resolved the way the
  shim resolves it, never against a hardcoded list of builtin names.

  Scoping the guard that way rescoped the peel rule with it, because the peel rule cites the guard
  to define "carries shell syntax". Its provenance test is now three explicit branches, two of them
  keyed to the SHAPE of the carried string rather than the syntax in it, so neither inherits the
  top-level scoping:

  - The carried string is itself an `sh -c '<string>'`, a generated layer whatever the guard would
    say, since an operator's renderer is at most one `sh -c` deep. Without this branch the peel
    stops one layer early and hands back the two-layer wrap it was supposed to collapse.
  - The carried string begins with a guard-shim prefix. This skill never puts a shim inside an
    adapter, and sealing one there hides it from the prefix rule, which strips only leading
    prefixes, so the composed wiring named that sibling shim a SECOND time and ran its tee twice
    on every refresh.
  - The carried string is a command the guard would wrap, the only shape this skill's own adapter
    ever carries.

  Absent all three the `sh -c` is the operator's and is preserved. One shape stays ambiguous by
  design: a single `sh -c` over a merely-quoted command, which the buggy guard also emitted and
  which carries no evidence either way. It is preserved, at the cost of one spurious shell per
  refresh, because peeling on a guess costs a broken statusline.

  What makes a re-run byte-identical is that peel and wrap are inverses, not a fixed layer count.
  The printed wiring carries no `sh -c` for a plain renderer, one for a renderer with top-level
  syntax, and two where an operator's own `sh -c` sits inside one that needs wrapping (an
  unwrappable `&&`, say). Each of those is idempotent at its own count.

- **`check` no longer reports a differing installed shim as harmless.** The report said an older or
  hand-edited copy "still resolves the newest tee", which stopped being true when
  `# shim-revision: 3` added the orphan skip: a copy predating it picks by mtime alone, so it also
  resolves a tee left behind by an UNINSTALLED plugin and keeps teeing for the whole ~14-day grace
  window. `check` now states which of the two behaviors the installed copy has.

## [0.5.1]

### Changed

- **`setup`'s shell-wrapped statusline step now verifies its escaping by running a command instead
  of asking for a mental round-trip.** The check is `printf '%s\n' '<escaped original command>'`,
  compared against the original. Its single-quoted argument reproduces exactly the quoting context
  the emitted `sh -c '<escaped>'` uses; a double-quoted wrapper would instead let the outer shell
  expand any `$(...)` or backticks in the operator's own command before the check ever ran.

## [0.5.0]

### Changed

- **The zone-crossing report is split by audience: the continuation menu goes to the operator, the
  counter-steer goes to the model.** The hook injected one block into model context naming the zone
  and then enumerating four continuation options, namely continue, `/clear`, handoff-then-`/clear`
  and `/compact`, plus the `/session-flow:workflow` router. Those are precisely the behaviors a
  model guide reports current models are already predisposed to volunteer, and handing them to the
  model as a menu manufactures that initiative rather than replacing it: the measurement decides
  only *when to ask*, while the model still decides *whether to stop*. That is a live finding under
  the `claude-config` instruction-audit catalog's check I23, which this repository ships.

  The menu now renders on `systemMessage`, the operator channel, whose whole content is a human's
  choice to make. `additionalContext` carries the zone determination plus the counter-steer:
  this is a measurement and not a decay signal, degradation shows up in the model's own output
  rather than in a zone word, so do not volunteer to end the session, summarize, hand off, or trim
  work on the strength of the reading. The `dumb` zone keeps its extra clause, restated as the
  model-independent fact it always was: compaction distance is short, so write expensive
  conclusions to a durable note as they stabilize.

  **The counter-steer is stated inline rather than delegated** to the `playbooks:fable-5` doctrine
  that also carries it. The two plugins are independently installable with no dependency wiring, so
  a `context-usage`-only install previously received the menu with nothing in context to interpret
  it against.

  **The model channel states ownership, never delivery.** It says continuation is the operator's
  call; it does not say the operator has seen the menu. No documented hook behavior tells a hook
  whether an operator is present. `systemMessage` is documented only as a message shown to the
  user, with nothing said about non-interactive runs, so a delivery claim would be a fact the hook
  cannot know in *any* mode, not only headless ones. Emitting to an unread operator channel is
  harmless; telling the model a human holds the choice when none does is not. A regression assertion
  locks it, because the sentence is the kind that creeps back on a rewording pass.

  **The `hook-observability` convention is amended in the same change**, because this is the first
  fleet payload that is neither a prerequisite-skip nor a content-mutation notice. Its
  advisory-findings exclusion now names its own predicate, *who can act*, and admits a carve-out
  only on three conditions together: the payload is a choice whose only legitimate actor is the
  human, the model channel separately carries the determination the model does need, and the
  emission is keyed to a state transition. The convention also now forbids any model-channel text
  from asserting operator presence, fleet-wide. This **creates** an exception rather than codifying
  practice, since every other `systemMessage` site in the fleet is a prerequisite skip or a
  formatter's content-mutation notice, and the conformance section says so, so a second site
  re-reads the conditions instead of following the precedent.

  **Firing cadence is unchanged**, deliberately. Whether a four-option exit menu belonged on the
  `smart → acceptable` crossing was an open calibration question; it dissolves rather than gets
  answered, because the model-facing payload no longer carries a menu at any zone, and a budget
  rendered to a human is outside I23's subject entirely. Zone mechanics, bands, state, kill switch,
  and telemetry are untouched.

## [0.4.9]

### Changed

- **Zone-crossing guidance no longer asserts context degradation as a universal fact.** The
  injected text stated "Response quality degrades as context occupancy grows" unconditionally and
  told the model the dumb zone means measurable degradation, a premise that is stale on models
  whose vendor guides state consistency through the full window (the Opus 5 prompting guide's
  long-context bullet), while the bands can resolve `dumb` at 400k of a 1M window where compaction
  is not in play. The guidance now conditions the degradation claim ("on many models… onset varies
  by model"), names the bands as tunable defaults (`zones.json`), and keeps the model-independent
  part unconditional: compaction distance shrinks regardless. Zone mechanics, bands, and
  telemetry unchanged.

## [0.4.8]

### Fixed

- **All four hooks declared a 10-second timeout they could not meet on Windows, so the hook was
  cancelled instead of run.** A consuming session on Windows/Git Bash reported
  `zone-crossing-inject.sh` overrunning on essentially every firing across a ten-session chain
  (10.6–21.4 s observed against `timeout: 10`), which meant the zone enforcement never took effect
  while still charging its full wall-time cost. Every registration in `hooks/hooks.json` now
  declares `60`.

  Re-measured on Windows 11 / Git Bash after the 0.4.6 spawn reduction, 18 samples per path: the
  typical case now fits comfortably (means 2.7–10.6 s), but the tail does not.
  `zone-crossing-inject.sh` still reached **22.0 s**, and `post-compact-mark.sh`, whose exposure
  the report could only infer, reached **12.4 s**, both over the old cap. `zone-gate.sh` peaked at
  2.8 s and showed no overrun; it is raised for uniformity and tail-safety, not because it was
  failing. The tail is environmental, not payload-driven: a small `UserPromptSubmit` payload took
  22.0 s while a 150 KB `PostToolBatch` payload took 6.7 s, on a host with Defender real-time
  protection enabled. Sizing has to survive an antivirus-stalled process spawn, not just the median.

  Why 60 and not 30: the measurement times the script alone and excludes the harness's own
  hook-launch overhead, so 22.0 s is a floor rather than a p100, and 30 would leave under 8 s of
  margin on an already-optimistic number. 60 is ~2.7x the observed floor while staying an order of
  magnitude below the harness's own 600 s `command` default, so a genuinely hung hook still cannot
  stall a session for ten minutes. `guardrails` and `disk-hygiene` already declare 60 in this
  marketplace.

  Contract note, verified against <https://code.claude.com/docs/en/hooks> (fetched 2026-08-08):
  `timeout` is *"Seconds before canceling. Defaults: 600 for `command`, `http`, and `mcp_tool`; 30
  for `prompt`; 60 for `agent`. `UserPromptSubmit` lowers the `command`, `http`, and `mcp_tool`
  default to 30, and `MessageDisplay` lowers it to 10."* So 10 was never a harness default here. It
  was authored, narrowing the `PostToolBatch`, `PreToolUse`, and `PostCompact` budgets to 1/60th of
  what the harness allows. The 30 documented for `UserPromptSubmit` is stated as a *default*; the
  page does not say whether it also caps an explicit larger value, so 60 is declared there on the
  understanding that a clamp to 30 would still clear the measurement. The page likewise says only
  "Seconds before canceling" about exceeding the budget. What a cancelled hook reports, and whether
  sibling hooks continue, is not documented and is not assumed here.

  This is the immediate remedy, not the durable one: the underlying per-invocation cost on Windows
  is still real, and a 60 s cap only stops a slow hook from becoming an absent one. Consumers who
  want the overrun visible can point `HOOK_TELEMETRY_SINK` at a sink. Every hook already emits
  `duration_ms` per invocation.

## [0.4.7]

### Fixed

- **Every hook loads again; the manifest was pointing at a file Claude Code had already loaded
  (#1985).** `plugin.json` set `"hooks": "./hooks/hooks.json"`, the default path the harness
  discovers on its own. The second registration was rejected as a duplicate and the whole hook file
  failed to load with it, so zone-crossing injection, the blocking gate, and the PostCompact
  evidence-degraded marker were inert on every machine that installed the plugin, and the
  `context_usage_hooks_enabled` and `zone_hook_mode` settings had nothing to switch. The manifest
  field exists for hook files at non-default paths; the default one needs no entry. `claude-ops` and
  `guardrails` already ship `hooks/hooks.json` with no manifest key, which is the shape this now
  matches.

## [0.4.6]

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

## [0.4.5]

### Fixed

- **The reader contract withdraws an unresolvable citation behind the token shape.** The token-shape
  rationale co-cited "Anthropic system-card fixed-point evals" as evidence that degradation tracks
  absolute tokens rather than window fraction, a claim carried at "Primary research + official /
  High confidence" on #1475's provenance table. The citation names no card, and the only Anthropic
  system card in this workstream's corpus (Claude Opus 5, re-fetched 2026-08-04 and byte-identical
  to its capture) contains no evaluation of any name measuring degradation as a function of context
  length. An exhaustive sweep of that card found zero occurrences of "fixed point", zero of every
  standard long-context benchmark name, and no length axis on the two near-misses ("character
  drift" is an LLM-judge score averaged over ~3,200 investigations with no length variable; "context
  drift" is prose in a cyber benchmark's design rationale). The card's sole long-context section
  (§8.9, ProgramBench) reports pass rate across five episodes, each starting from a *fresh* context
  budget, and the score **rises** 83%→93%, a reset-and-continue improvement curve, not a
  within-context degradation curve.

  The clause now cites the Chroma context-rot report alone, plus a one-line standing rule that a
  system card is cited here by name and section or not at all. The full reasoning lives in this
  entry rather than in the contract, which is a live document and not a place for dated withdrawal
  narration. Deliberately **not** substituted: the card's 200k compaction trigger in the BrowseComp
  harness. That is the tempting replacement, being the one absolute-token threshold inside a 1M
  window, but it is a harness choice about *when to compact* with no stated rationale, not evidence
  about quality. Other Anthropic cards do publish long-context retrieval evals at absolute context
  lengths, so the underlying proposition may be supportable; it is not supportable from an unnamed
  card, and no replacement is asserted until one is read and cited by name.

  **No behavior changes.** The token shape's other two rationales are independent of this citation:
  output tokens occupy the window, and 50% of a 1M window is not 50% of a 200k window. The band
  values themselves were always declared judgment defaults rather than derived from it.

## [0.4.4]

### Fixed

- **The shim no longer runs an uninstalled plugin's tee (#1787).** `claude plugin uninstall` does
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
  stays rejected.
- **`setup` no longer adds an `sh -c` layer per run (#1787).** "Unwrap before you compose" stripped
  guard-shim prefixes but not the `sh -c '<escaped …>'` adapter the skill's own shell-syntax guard
  prints, so a rerun read that adapter as the renderer, found shell syntax in it, and wrapped it
  again, one layer per run. Unwrapping is now two rules applied until a pass strips nothing, so
  several layers from earlier reruns collapse rather than only the outermost, and a rerun over
  already-correct wiring prints byte-identical wiring. The adapter rule establishes provenance
  before it peels: because the skill emits an adapter only for a renderer carrying shell syntax, an
  `sh -c` over a string carrying none is the operator's own and is preserved. Peeling
  `sh -c 'ulimit -n'` would leave the shim `exec`-ing a shell builtin with no shell, exiting 127.

## [0.4.3]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite,
  or autocorrect then ran on throwaway files that are not project content and carry no project
  config to opt out with; the reported case was `spelling` autocorrecting a shell variable in a
  scratch script and silently breaking it. The guard now rejects a file inside the OS temp tree when
  the project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, as in a `mktemp -d` fixture checkout, which is how this repository's own
  hook suites run, its files are still accepted. Temp roots come from `TMPDIR` / `TMP` / `TEMP` plus
  the POSIX defaults, canonicalized through the same pipeline the membership comparison already
  uses. Synced from `lib/hook-utils.sh`.

## [0.4.2]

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

## [0.4.1]

### Changed

- **`context-zone.sh`/`statusline-tee.sh` (and their test files) annotated
  for the shell-portability-lint gate's newly-active `date -d` class
  (#1510).** These scripts' GNU-first/BSD-fallback `date -d ... || date -j
  ...` chains are correct dual-dialect code; most span a line break so the
  gate's same-line auto-guard doesn't recognize them. Each site now carries
  a `portability-ok:` annotation. No behavior change.

## [0.4.0]

### Added

- **Zone-crossing hooks: the first shipped consumer of the plugin's own contract (#1475).**
  `hooks/hooks.json` registers four handlers, all fail-open, all covered by co-located
  `*.test.sh` contract tests:
  - `zone-crossing-inject.sh` (`PostToolBatch` + `UserPromptSubmit`): injects continuation
    guidance via `additionalContext` ONCE per transition into a worse zone, and silent while the
    zone is unchanged, improving, or `unknown` (no data is not a transition, and `unknown` never
    updates the per-session state). PostToolBatch fires once per parallel batch before the next
    model call, which replaces the per-tool dedupe a PostToolUse design would have needed;
    UserPromptSubmit covers turns that begin without a prior batch. The injected message carries
    a minimal generic continuation tree plus presence-gated pointers to `session-flow:handoff`
    and `session-flow:workflow`.
  - `zone-gate.sh` (`PreToolUse`, matcher `Write|Edit|NotebookEdit|Agent|Workflow`): the
    `blocking` posture, inert under the default `advisory` mode; in `blocking` mode it denies
    matched calls only on a FRESH dumb-zone snapshot past a per-session grace budget
    (`zone_gate_grace_calls`, in-script default 20). Fail-open on `unknown` and on every missing
    prerequisite. Handoff-path writes are exempt, and read-only tools, Bash, and Skill
    invocations never match, so a session told to stop can always write its handoff and always run
    the handoff skill (no deadlock by construction).
  - `post-compact-mark.sh` (`PostCompact`, side-effect-only per the upstream event contract):
    persists the evidence-degraded marker
    `~/.claude/context-usage/context/<session_id>.compacted` (`compacted_at`, `trigger`
    manual|auto|unknown), closing the reader contract's documented "the snapshot cannot tell you
    compaction happened" gap, re-arms the blocking gate's grace budget (a fresh budget, not a
    disarmed gate: both zone consumers treat a marked session's effective zone as dumb
    regardless of its post-compaction numbers, so the marker is never write-only), and prunes
    sibling markers on the tee's 14-day cutoff. jq-free by design, mirroring the
    rate-limits StopFailure recorder.
  - All three hooks read stdin through a plugin-local chunked drain loop (`hooks/payload.sh`,
    mirroring the tee's proven `read -N` pattern) instead of the shared lib's single bounded
    read, which on Windows/MSYS pipes times out on exactly the payloads these events carry:
    PostCompact's full `compact_summary`, a large Write's `tool_input`, PostToolBatch's
    serialized results (measured: ~80KB payloads already lost, which silently suppressed the
    marker and failed the blocking gate open for the biggest writes). Each hook carries a
    large-payload regression test that fails against the single-read form.
  - Config per `docs/conventions/hook-config-delivery`: non-safety knobs over channel B
    (`CLAUDE_PLUGIN_OPTION_<KEY>` env mirrors) with in-script defaults (the declared `default`
    field is not delivered to hook processes). New `userConfig`: `context_usage_hooks_enabled`,
    `zone_hook_mode` (`advisory` | `blocking`, matching the repo's shipped gate-posture enum),
    `zone_gate_grace_calls`. Telemetry envelopes registered as `zone-crossing-inject`,
    `zone-gate`, and `post-compact-mark` producers with data schemas under
    `docs/conventions/hook-telemetry/data/`. Hook state (last-seen zone, gate counters) lives
    under `${CLAUDE_PLUGIN_DATA}`, which is plugin-private and not part of the reader contract.
- **Window-class token bands + combination rule in the zone resolver (#1475).** The resolver now
  computes two zone shapes and combines them conservatively (the worse computable zone wins; one
  computable shape stands alone; neither → `unknown`. The rule is stated verbatim in the reader
  contract for consumers to inline): the existing percentage shape over `used_percentage`
  (distance to compaction; upstream computes it input-only), and a token shape over occupancy
  `total_input_tokens + total_output_tokens` (distance to quality loss, since degradation evidence
  tracks absolute tokens, not window fraction) against per-window-class bands selected by the
  largest class key ≤ `context_window_size`. Shipped token defaults: 200k class 100000/160000,
  1M class 200000/400000, all declared judgment defaults with named anchors (provenance table on
  #1475), equally low confidence on both rows; `zones.json` is the correction path. TWO independent
  gates protect the token shape: a **version floor** (the snapshot's new `cli_version` must be
  present, purely numeric dotted, and ≥ 2.1.132, because before that release the token fields were
  cumulative session totals, and a cumulative value BELOW the window size is indistinguishable from
  a real occupancy, so numbers alone can never rule it out), and the **plausibility guard**
  (occupancy > window size → not computable) for corrupt or forged data. `zones.json` gains an
  optional `token_bands` object validated independently of the percentage keys. Absent is
  zero-config, so every existing v1 file keeps working unchanged; the percentage keys are retained
  with a recorded retirement trigger (they answer distance-to-compaction, which the token shape
  cannot; they retire when no shipped consumer inlines the percentage floor).
- **`statusline-tee.sh` tees `cli_version`**, the statusline payload's top-level `version` field
  (the Claude Code version), copied only when it is a string and never fabricated. It is the
  signal the token-shape version floor above needs; an absent one simply leaves the percentage
  shape standing alone.
- Setup skill seeds/repairs the v2 `zones.json` shape (including adding shipped `token_bands` to
  a v1 file on `apply`), and `check` now reports hook **registration**, hook-set **activation**
  (the `context_usage_hooks_enabled` kill switch read from its configured value, `UNKNOWN` rather
  than "active" when unreadable), and **gate posture** (`zone_hook_mode`) as three separate facts.
  Equating plugin-enablement with active hooks reported the opposite of the runtime state
  exactly when an operator was diagnosing missing injections or gating. Reader contract documents
  the occupancy definition, combination rule, version floor and plausibility guard,
  evidence-degraded marker, hook surface, and band provenance, and its capability table now
  classifies per shape rather than dropping the whole reading to `unknown` on one missing field
  (which contradicted the combination rule it sits above); README updated to the five-part
  overview.

### Fixed

- **The blocking gate's grace counter is now atomic.** Claude starts matched tools in parallel, so
  several `PreToolUse` hook processes ran concurrently against one session's counter; a
  read-modify-write let them all read the same count and record the same increment, so far more
  than the configured budget was allowed (measured 6–7 allowed of 24 concurrent calls against a
  budget of 4). Each call now appends one byte and takes the file size as its count. Single-byte
  `O_APPEND` writes do not interleave, so at most `zone_gate_grace_calls` calls can observe a
  count within budget, and the only residual error is over-denial, the conservative direction for
  a gate.
- **`zone_gate_grace_calls` is parsed as base 10.** A digit-only value with a leading zero (`08`)
  cleared validation but is an octal literal in Bash arithmetic: the comparison errored on the
  invalid digit, evaluated false, and denied the FIRST call instead of allowing eight. The value
  is now length-bounded and normalized once, which also keeps the deny reason and the telemetry
  payload carrying a canonical decimal (`{"grace":08}` was invalid JSON).
- **`zone-crossing-inject.sh` fails open silently when the zone state file cannot be persisted**
  (full or newly read-only filesystem). The write failure was previously swallowed (`|| true`),
  so the hook fell through and compared the current zone against the same stale `last` on every
  subsequent `PostToolBatch`/`UserPromptSubmit`, re-injecting the ~1KB guidance block every call
  instead of once per transition, at the worst time to spend extra context. The hook now emits
  telemetry `status:error` and exits immediately on a persist failure instead of injecting.
- **`post-compact-mark.sh` reports the marker's actual write outcome in telemetry.** A failed
  temp-file write or a failed atomic rename into place was swallowed, and the hook still emitted
  telemetry `status:ok`, telling operators the evidence-degraded marker was recorded when
  consumers will never see it. The write-and-rename result is now tracked and telemetry reports
  `error` on either failure path; the hook still always exits 0 (PostCompact has no decision
  control, so the marker's own success is signaled through telemetry, not the exit code). A
  directory occupying the contract marker path counts as a persist failure for the same reason:
  `mv` onto a directory SUCCEEDS by moving the temp file inside it, so the hook reported `ok`
  while consumers found nothing readable at the path. The rename is now refused up front, which
  also stops a temp file being stranded in that directory on every compaction.
- **Both stateful hooks fail open instead of writing state into the working directory.**
  `zone-gate.sh` and `zone-crossing-inject.sh` resolved their state root as
  `${CLAUDE_PLUGIN_DATA:-${HOME:-.}/.claude/context-usage}`, so with neither variable set the
  blocking gate's grace counter and the injector's last-seen zone landed under `./.claude/`,
  relative to whatever directory the hook process happened to start in. A counter that resets
  with the working directory is not a budget, and a last-seen zone that moves with it cannot
  hold the once-per-transition contract (the injector would re-emit on every `cd`). Both now
  require an explicit root and exit 0 without it, matching the doctrine `post-compact-mark.sh`
  already applied to its marker path. `HOME` is set by Claude Code in practice, so this changes
  no normal session.
- **The handoff exemption's path extraction uses the file's own jq helper.** `zone-gate.sh` read
  the target path with an open-coded `jq -r … <<<"$INPUT"` while its other two extractions went
  through `hook::jq_field`; it now uses the helper too, which is the idiom for whole-payload
  reads, CR-strips the value, and keeps the exemption path off bash's here-string size heuristic.
  No behavior change was observed. A 200KB here-string completes on bash 5.3.9 (Cygwin), which
  routes an over-capacity here-string through a temp file rather than a pipe, so this is
  consistency, not a hang fix. A 70KB handoff-path Write is now covered end-to-end, which does
  exercise the chunked payload drain.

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
- `skills/setup` `apply` now installs the shim (byte-identical copy to
  `bin/statusline-shim.sh` in the plugin's runtime directory, idempotent, inert until the operator wires it)
  alongside the existing zones.json seed/repair.

### Changed

- **Wiring is now the shim, not the tee** (breaking for the printed wiring only; existing wiring
  keeps working until the next update). `setup check` prints
  `bash <runtime directory>/bin/statusline-shim.sh …`, gained an installed-shim state check,
  and reclassifies a statusline wired to a version-pinned plugin-cache path as LEGACY wiring
  regardless of whether that file currently exists. The old state only flagged a path mismatch.
  Rationale: `${CLAUDE_PLUGIN_ROOT}` is version-pinned and the old version directory is pruned
  ~14 days after an update, so cache-path wiring stops teeing at the next bump and then breaks the
  operator's whole statusline (`bash <missing>` → 127).
- `setup check` prints the sibling-composition wiring when `rate-limits` is also installed,
  and states the measured per-tee refresh cost (~0.6–0.9 s on Windows/Git Bash, spawn-bound).
- `setup check` **unwraps recognized guard shims before composing the wiring it prints**, so a
  statusline already wired through the sibling shim (or through this one) is not wrapped a
  second time. Re-wrapping produced a chain running one tee twice, a duplicated write and
  another 0.6–0.9 s on every refresh, whenever the plugins were configured in sequence or
  `check` was simply re-run.
- The **combined sibling wiring is gated on the sibling shim actually existing**. `rate-limits`
  being installed is not enough: its shim is written by its own `setup apply`, and printing a
  command that names a missing file reintroduces the `bash <missing>` → 127 failure this whole
  change exists to remove. When the shim is absent the single-shim form is printed instead,
  with the sibling's `apply` named as the step that unlocks the combined form.
- **Uninstall guidance is now ordered**: unwrap `statusLine` FIRST, then remove
  `~/.claude/context-usage/`. The previous "either order" wording let an operator delete the shim
  while the wiring still named it, which is the 127 failure again, and the shim's own fallback
  cannot cover it, because the fallback lives in the deleted file.

## [0.2.0] - 2026-07-24

### Changed

- **`/context-usage:setup apply reset` is renamed `apply defaults`.** The setup contract reserves
  `reset` for teardown-plus-apply, converging to the *absence* of the plugin's config and then
  reconfiguring. This action does the opposite: it converges forward, setting both recognized band
  keys to the shipped defaults while preserving every unrecognized key and never removing the file.
  An operator reading `reset` against the contract's meaning would expect their custom keys gone.
  The argument now says what it does. Callers passing the old token get no silent fallback, and
  there is no compatibility alias, per the contract's clean-break stance.
- **The setup skill states the reason it owes an `apply` at all.** It cited the "narrow-write
  carve-out" and a repository-level document, which named the shape without naming the condition
  that selects it. The Purpose now says it directly: the statusline surface and the `jq`
  prerequisite are unwritable, but this plugin also owns exactly one writable artifact,
  `zones.json`, whose schema it defines and whose values the operator may edit. One writable
  owned artifact is what obliges a narrow `apply` rather than a check-only setup.

### Fixed

- **The reader contract no longer cites a repository-level document.** Its no-`experimental.monitors`
  note pointed at `docs/PLUGIN-PHILOSOPHY.md`, a path absent from an installed plugin's cache,
  which is exactly where sibling-plugin consumers read this contract, so the citation resolved to
  nothing for its real audience. The note now states the reason itself (Monitors is experimental;
  this plugin takes no dependency on one until it stabilizes) rather than pointing somewhere
  unreachable.

## [0.1.0] - 2026-07-24

### Added

- `scripts/statusline-tee.sh`: transparent statusline wrapper teeing `captured_at` +
  `session_id` + the verbatim `context_window` object to the per-session snapshot path
  `~/.claude/context-usage/context/<session_id>.json` (atomic temp+rename, Windows rename retry,
  jq-missing visible degrade, session-id sanitization, 14-day sibling pruning, standalone mode).
- `scripts/context-zone.sh`: fail-open zone resolver printing `smart` / `acceptable` / `dumb` /
  `unknown`; shipped default bands 50/75 with `~/.claude/context-usage/zones.json` as the
  machine-scope override; malformed zones fall back visibly.
- `reference/reader-contract.md`: consumer contract covering the snapshot path pattern, file shape,
  10-minute staleness rule, fail-open capability table, zones.json shape, `${CLAUDE_SESSION_ID}`
  discovery + fallback, inline-floor byte-identity rule, zone-is-not-a-compaction-indicator rule.
- `skills/setup`: `check` (read-only: jq, wiring with stale-cache-path detection, live-session
  snapshot freshness, zones state, printed operator edit) and `apply` (seeds/refreshes zones.json
  only), with evals.
- Black-box test harnesses for both scripts (sandboxed `HOME`, 80 assertions total).
