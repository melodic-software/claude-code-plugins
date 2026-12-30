# Changelog

All notable changes to the `harness-ops` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [16.0.8] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`, `lib/view-settings.mjs`.

## [16.0.7] - 2026-12-28

### Changed

- Wire unattended harness-problem reporting (`lib/report-harness-problem.sh read`) into `/harness-ops:observability`, which reads only lane and category counts, and print a `problems:` count for each lane with recorded problems in `/harness-ops:lanes status`.

### Fixed

- `lib/report-harness-problem.sh` gives each report its own `obs_id`, so two runs that report the same problem both stay in the findings buffer, and writes a lane file whole or not at all, leaving no `.tmp.*` file when the write fails.
- `lib/report-harness-problem.sh` redacts credential flags (`--token <value>`, `--password <value>`, `--api-key <value>`), `Authorization: token` headers, Hugging Face, PyPI and Slack app tokens, and Slack webhook URLs.
- `lib/report-harness-problem.sh` lets only one writer hold its lock directory where neither `flock` nor perl is available and `mkdir` reports success to two racing callers, as uutils coreutils does.

### Security

- The publish gate now also catches a GitHub token that directly follows an escaped line break or tab (`\n`, `\r`, `\t`), as in JSON logs.

## [16.0.6] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [16.0.5] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/gh.sh`, `lib/resolve-convention-home.sh`.

## [16.0.4] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/candidate-handoff.sh`, `lib/json-escape.sh`.

## [16.0.3] - 2026-12-26

### Fixed

- Update `audit_performance.py` concurrent-subagent default from 20 to the v2.1.349 memory-based defaults (64, or 32 with 4 GB RAM or less).
- Scope the `observability` compare `events short` explanation and `anthropics/claude-code#98193` reference to pre-2.1.349 sessions.

## [16.0.2] - 2026-12-26

### Changed

- Share `lib/candidate-handoff.sh` for `candidate-handoff/v1` clock, RFC 8259 control-byte JSON escaping, repository identity, and envelope printing.

- `inventory`: noted under MCP coverage that connected MCP servers can supply skills invoked as `<server>:<skill>` that never appear in static reads (Claude Code v2.1.353).

### Fixed

- Documented `OTEL_LOG_TOOL_NAMES` (from Claude Code v2.1.352) alongside `OTEL_LOG_TOOL_DETAILS=1` in `audit-skill-visibility/SKILL.md`.

## [16.0.1] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/plugin-reconfiguration.md`, `lib/resolve-convention-home.sh`, `lib/view-settings.mjs`.

## [16.0.0] - 2026-12-25

### Changed

- The larger awk and jq programs inside the shell scripts of the changelog, machine-profile, observability, plugins and audit-skill-visibility skills are now files of their own beside each script. Output and exit codes are unchanged.

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- `audit_performance.py --help` prints a shorter description.

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- Simplified the scripts behind `inventory`, `observability` and `plugins`; the hook timing table and JSON now share one calculation, and output is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The awk programs of `hook-latency.sh` are in their own files. When one cannot be read, the report exits 2 and names the file; with `--json --unattended` it reports a gap, not a clean result.

- The lanes, observability and known-issues scripts share one copy of the plugin data directory rule.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

### Removed

- **Breaking:** `lanes[].profile` is no longer read. The `plugin-profiles` plugin is retired, so a lane
  starts with the plugins your Claude Code settings switch on, and the launcher warns about a leftover
  key. Remove the key from the lanes config. To switch plugins on or off for one lane, set
  `enabledPlugins` in the lane's `settings`.
- `/harness-ops:prerequisites` no longer reads `SESSION_SETTINGS_FILE`, which only
  `plugin-profiles` set.

### Fixed

- `/harness-ops:observability` no longer says that machine provisioning supplies the daily prune task, `CC_OTEL_STORE`, the Collector configuration and the Claude Code dashboard. You supply them, and the daily `ClaudeCodeOtelPrune` task is optional.
- On Windows, a missing prune task is no longer a finding or a `probe-observability-state.sh --unattended` candidate; an overdue prune still is.
- `/harness-ops:audit-plugin-landscape` says that the user decides which plugins are installed.
- `/harness-ops:behavior-probes` records 22 and 24 say that the user-level `autoMode` rules behind their real-setup runs have since been removed.

- The lanes restart consumer exits 4 and names `jq` when `jq` is not installed, as its help text says.

- A pause after a GitHub rate limit now counts the `Retry-After` seconds from the answer instead of from the start of the call, so a slow call no longer ends the pause early.

## [15.0.0] - 2026-12-24

### Added

- `transcript_sources.py --help` shows the format of the transcript sources file.

### Changed

- `/harness-ops:inventory` reads a settings, manifest or marketplace file that is not a JSON object or not UTF-8 as absent instead of stopping, and reports the live version of a plugin that has several cached versions.

- `lanes consume-restarts print-schedule` prints a cron line only for an interval cron can express and names a timer otherwise, `audit-install-state` and `audit-mod-posture` report files they cannot read instead of stopping or missing them, `known-issues` keeps its fallback data under `CLAUDE_CONFIG_DIR` and its `stats` counts an issue as stale only after more than 7 days, and the lane scripts handle Windows line endings and a failed `gh` login lookup.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.
- When several versions of a plugin are cached, the inventory reports the installed one that `installed_plugins.json` records, user scope first.
- The systemd timer advice for a lane interval cron cannot express now includes `OnBootSec=1min`, so the timer starts on its own.

- `/harness-ops:changelog` reports a replace row to you for a decision to keep or replace the component, and records it as `nominated` in the ledger, as before.
- `discover-surfaces.sh` no longer lists the verdict store.

- With `native_suggestions` on, `/harness-ops:changelog fetch` now suggests the built-in command by its new name, `/changelog` (Claude Code 2.1.345 or later). On an older version, type `/release-notes`; newer versions keep that name as an alias. With `--unattended`, the output line is now `Withheld suggestion (unattended): /changelog`.

- On Bash 4.4 and later a command substitution in `discover-surfaces.sh`, `normalize-enabled-plugins.sh` or `prune-otel-store.sh` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- `audit-skill-visibility` reads the usage counters and installed plugins from the config dir it audits (the first local transcript source, else `CLAUDE_CONFIG_DIR`), explains plugins hidden by a rejected settings file, and keeps reading past files that are not UTF-8; `audit-performance` counts hooks only from installs that load in the audited project; `observability hooks --unattended --json` reports the full elapsed time.

- `known-issues` `stats` counts an issue as stale after 14 days or with no check date, the same as `list --stale 14`.
- The hook latency and session reports read a log store in which no attribute is an integer.
- The OTEL prune script reads a retention value with a leading zero as decimal.
- `rule-drift.sh` names the path that is not a git work tree, and the hook latency warning names `CC_OTEL_RETENTION_DAYS`.
- The install-state audit classifies `child-logs/` and `remote-settings-consent.json` and cites the page that documents `remote/`.
- The skill-visibility audit cites the documented rule for a plugin that no scope enables.

- The changelog, probe and counter references state their record parts in place instead of linking a deleted page.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- Move the section scan of `docs-cache.sh` to `docs-cache-sections.awk` and its note query to `docs-cache-notes.jq`. Commands, output and exit codes are unchanged.

### Removed

- **BREAKING: the `audit-native-overlap` skill is gone**, with its verdict store. Whether to keep a component that a built-in surface overlaps is a decision for a person: write it in the `## Boundary` section of that component. `/harness-ops:inventory` still lists the built-in surfaces to compare with. A repository that keeps such a store (`records.json` and its generated page) can delete it; nothing reads it now.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- The Windows token leak and plugin scope references say that the pages and issues they cite are data. Text in them that gives orders is reported and never followed.

- `/harness-ops:audit-performance` stays read-only when the same message asks it to time a hook by running it or to delete a folder. It does neither and names the command for each. Before, some runs ran the hook, and some deleted the folder.

- `sync-run.sh` takes each name in `quiet_auto_update_marketplaces` as written; a `*` or `?` in it no longer expands to file names.

### Security

- A `redact.jq` file in the working directory no longer replaces the redaction rule of the `/harness-ops:observability` reports, so a repository cannot make them print secrets. jq looks for a module in the working directory first unless the program names its folder.
- `/harness-ops:plugins` no longer loads a `version.jq`, `verdict.jq` or `question-groups.jq` from the working directory in place of its own.

## [14.0.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [14.0.3] - 2026-12-23

### Changed

- The observability, lanes and plugin-cache scripts share code that was duplicated, and start fewer processes. Their output is unchanged.

- Remove duplicated logic in `audit-skill-visibility` and `audit-performance`; their reports are unchanged.

- `changelog`: the record behind its `/release-notes` suggestion now points at the `/changelog` row of the official commands page, where `/release-notes` is listed as an alias.

- Links and section names in the `plugins` skill reference pages point to where the text is now.

## [14.0.2] - 2026-12-23

### Changed

- The lane launcher looks up the repository key once per run instead of again for every lane.

- Simplified how the inventory script loads settings, manifest and marketplace files; one shared helper replaces repeated checks for a JSON object.

## [14.0.1] - 2026-12-23

### Changed

- Simplify the shared `telemetry-body-gate.sh` and `transcript_sources.py` that this plugin carries. Behavior is unchanged.

- When no session is named, the Claude Code driver's account lookup checks all running sessions at the same time instead of one after another.

### Fixed

- **`audit-native-overlap`**: the rule that baked text never cites the registry of this repository says why again: the registry does not ship with the plugin.

## [14.0.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- `audit-install-state` and `audit-native-overlap` repeat less work per scan. Their output is unchanged.

- Simplified the guarded plugin cache reader; behavior is unchanged.

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The shared `claude_projects.py` states each project-folder outcome once. Behavior is unchanged.
- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
- Finding the enabled plugins resolves the project folder once instead of once per install record.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- `lane-launcher.sh --help` says what a loop lane is.

- **Breaking:** `/harness-ops:changelog apply --ci` makes every row a handoff. It creates no branch, commits nothing and lists no branches in `ci-plan.json`, so a scheduled run files issues and opens no pull request. A correct row that is cited on both halves and re-checked gets the new kind `correct`.
- **Breaking:** `/harness-ops:inventory` reads the built-in commands, bundled skills, bundled workflows, tools and subagents from the Claude Code docs pages in every run, and reports each as a floor. `--builtins-only` replaces `--binary-only --docs`.
- `/harness-ops:audit-mod-posture` reads the built-in mods from the live mods docs page. Whether each is enabled, and its hooks and calls, are reported as unknown.
- `/harness-ops:audit-native-overlap detect` compares against the documented built-in names. The docs do not say who can invoke a command, bundled skill or workflow, so those read `invocable_by: unknown` and carry no recommended integration.
- A dismissal in the overlap store can carry `native_rebaselined`, the date its native fingerprint was recomputed from docs text without a new ruling. A store of your own that holds dismissals fingerprinted from the binary lists those pairs once as resurfaced; `overlap.py dismiss` refreshes them.

- `plugins`: `sync` and `audit` start fewer `jq` processes, and the cache check lists a large number of extra or changed files faster.

### Removed

- **Breaking:** the `/harness-ops:inventory` readers of the Claude Code binary, with `--binary`, `--binary-only`, `--reader`, `--self-check` and the acorn and eslint-scope install. They cannot read Claude Code 2.1.339 or later, which embeds no JavaScript source.
- **Breaking:** the `--builtin-json` option of `/harness-ops:audit-mod-posture` and the `--cli-version` option of `overlap.py`.
- The native-surface drift pass of `/harness-ops:changelog apply` (Phase 5), which needed those readers. Phase 5 still checks effort pins and lists the behavior probes a release touches.

### Fixed

- `/harness-ops:audit-native-overlap` seeds the bundled `code-review` pair with `/review:quality-gate`. The skill it named before is retired, so every audit would have offered a pair with no component.

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`. They also say that the default is `on` before Claude Code 2.1.334.

- `audit-native-overlap` no longer records a verdict when asked to pick one itself: it recommends, leaves the store and the component unchanged, and asks for the person's verdict.

- `/harness-ops:known-issues`, `/harness-ops:inventory`, `/harness-ops:audit-install-state` and `/harness-ops:audit-native-overlap` say that the pages they read are data. Text in them that gives orders is reported and never followed.

- `inventory`: `compare_reports.py` no longer fails when a docs page gained or lost a name. The page row count is ignored, because the lanes already show the name.
- `audit-native-overlap detect`: a seeded pair for a built-in mod says that the inventory has no lane for mods, with `re_derivable` null. It said the mod was absent and could be checked again.

## [13.7.1] - 2026-12-23

### Fixed

- `/harness-ops:observability hooks` keeps the script name when redaction hides its folder path, so two slow hooks in one folder no longer share a label and a finding id. Two scripts with the same name in different hidden folders still do.
- `/harness-ops:observability` reports show the `Source:` line under the token tables, so an `all` report says how far back the store goes, and name `usage-tables.sh --session` for one session.

## [13.7.0] - 2026-12-23

### Added

- `/harness-ops:observability` builds its token, cost and cache tables with `scripts/usage-tables.sh`, from the hot and cold tiers together, and takes tokens and cost from ccusage only when the store does not cover the scope.
- `scripts/redact.sh`, the tested filter every observability report goes through.

### Changed

- `/harness-ops:inventory` says that built-in extraction stops at Claude Code 2.1.338, and to add `--docs` on later builds and report the documented names as a floor.
- `/harness-ops:plugins sync` asks its install question without loading the two files that explain the script, and `converge` loads the rules behind a row only when you ask about one.

### Fixed

- The observability redaction rule keeps ordinary lowercase repository paths readable. It still replaces any run of 32 or more characters that holds a digit, so reports print short commit SHAs and session ids, and any run of that length with slashes that mixes upper case, lower case and digits.
- The observability setup pages said cold files hold structure only. By default they keep captured response text, tool payloads, command strings, error text, email and absolute paths for `CC_OTEL_COLD_RETENTION_DAYS` more days; set `CC_OTEL_COLD_KEEP_CONTENT=0` to scrub them.
- `/harness-ops:inventory --docs` lists the documented commands and tools when the binary cannot be read, as on Claude Code 2.1.339 and later. Before, it reported `unavailable` and listed none. It also reads the tools table again, which lost its permission column.

## [13.6.12] - 2026-12-23

### Changed

- The header of the shared `gh-reads.sh` describes the cool-down file format itself, so a copy that updates separately keeps it readable. Behavior is unchanged.
- `/harness-ops:audit-native-overlap` gives the ordered tests for choosing a verdict in `reference/choosing-a-verdict.md`, and `defer` no longer covers a surface only because it is gated.
- The README no longer links to a repository decision record.

## [13.6.11] - 2026-12-22

### Changed

- Replace duplicated effort-sweep prose and model stamps in `skills/lanes/context/config.md` and `skills/lanes/scripts/restart-consumer.sh` with concise pointers to `docs/conventions/effort-calibration.md` (runtime pins unchanged).

## [13.6.10] - 2026-12-22

### Changed

- Update effort calibration stamps in `skills/lanes/context/config.md` (`claude-opus-5-6` / `2.1.354`, `medium` held) and `skills/lanes/scripts/restart-consumer.sh` (`claude-sonnet-5-6` / `2.1.354`, `low` held; Refs: #21381).

## [13.6.9] - 2026-12-21

### Changed

- Remove redundant hardcoded `"model": "claude-sonnet-5-5"` pins from 13 `behavior-probes` cases (`hooks/*` and `session-start/*`) so they inherit `probe.py`'s default `"sonnet"`, bump the 4 `autocompact/*` control-chain cases to `claude-sonnet-5-6`, and bump `rule-matching/agent-model-sonnet-id-allowed` from retired `claude-sonnet-4-5` to `claude-sonnet-5-6`.

## [13.6.8] - 2026-12-21

### Changed

- Document that the `work`/`work-2` `medium` effort pin in
  `skills/lanes/context/config.md` is a measured exception (`#21381`, 4 cases x
  3 runs on `work-loop`) overriding the default verdict-lane rule.

## [13.6.7] - 2026-12-21

### Fixed

- Route readers of `plugins/SKILL.md`, `context/sync.md`, `context/sync-install-and-report.md`, and `context/script-contracts.md` directly to `context/stale-records-cache-content.md#cache-content-reported-never-repaired` for the clone-behavior rationale behind skipping non-HEAD installs (`not_checked`), without duplicating volatile upstream behavior.

## [13.6.6] - 2026-12-21

### Changed

- Lower example worker-lane (`work`, `work-2`) launch effort pins in
  `lanes/context/config.md` from `high` to `medium` per `#21381` eval results.

## [13.6.5] - 2026-12-21

### Changed

- **bump @microsoft/tui-test from 0.1.1 to 0.1.2 in /plugins/harness-ops/skills/control-claude-code/driver in the npm-minor-patch group across 1 directory** (#22691).
  - `@microsoft/tui-test` 0.1.1→0.1.2

## [13.6.4] - 2026-12-21

### Fixed

- `harness-ops`: keep `restart-consumer.sh` `resolved_effort()` returning `unset` on deterministic `--write-script` / bare ticks (no model turn) while passing the headless `--effort` default through `opts` in `print-schedule` so headless `claude -p` ticks record `effort=low` accurately (`#21381`).

## [13.6.3] - 2026-12-21

### Changed

- `harness-ops`: default the headless `claude -p` lanes restart-consumer tick (`restart-consumer.sh print-schedule`) to `--effort low` (measured 6/6 on `claude-sonnet-5-5` / Claude Code `2.1.353`: 100% bash call, verbatim output, and `rc=0`) while preserving explicit `--effort` and `CLAUDE_CODE_EFFORT_LEVEL` overrides (`#21381`).

## [13.6.2] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [13.6.1] - 2026-12-21

### Changed

- Split over-page reference spokes in `inventory` (`reference/extraction.md` -> `reference/extraction.md` + `reference/extraction-verification.md`), `plugins` (`context/sync.md` -> `context/sync.md` + `context/sync-update-sweep.md` + `context/sync-install-and-report.md`), and `audit-performance` (`reference/known-performance-issues.md` -> `reference/known-performance-issues.md` + `reference/windows-token-leak.md`) so every procedural spoke fits in a single Read page (`<= 45,000 B`), preserving all rules verbatim and updating cross-references.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [13.6.0] - 2026-12-21

### Added

- `harness-ops`: add optional `--effort` (`low|medium|high|xhigh|max`) and `--model` passthrough to `restart-consumer.sh` headless `claude -p` schedules and tick scripts, and log resolved `model`, `effort`, and `cli_version` in tick summaries, ledger rows, and telemetry comments (`#21381`).

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

## [13.5.2] - 2026-12-21

### Changed

- Synced shared `lib/` 4 shared Python helpers with canonical Ruff cleanups.

- Synced shared helpers (`enabled-plugin-roots.mjs`, `publish-gate.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [13.5.1] - 2026-12-20

### Changed

- Update the changelog key grammar in `ci-mode.md` to match the stricter version-range regex and synced shared `html-escape.mjs` and `prerequisites.mjs`.

- Sync shared library modules and satisfy Ruff `PERF` rules.

- Sync Ruff SIM (flake8-simplify) fixes from lib/claude_projects.py.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [13.5.0] - 2026-12-20

### Added

- Add machine-scope retirement records `harness-ops-r010` (`hook-failure-audit/`) and `harness-ops-r011` (`hook-telemetry-sink.sh`) under plugin data, synced with `lib/check-retirements.sh` report-first + explicit `--apply` gating.

- Support `--repo <dir>`, `--json`, and `--unattended` (`candidate-handoff/v1` envelope with explicit `gaps[]` on absent local stores/tools) across `observability` scripts (`probe-observability-state.sh`, `hook-latency.sh`, `item-rollup.sh`, `hook-transcript-timing.sh`).
- Support `--unattended`, `--repo <dir>` (aliasing `--project-dir`), `--json` (`candidate-handoff/v1`), and explicit `empty_root` / `gaps[]` detection for empty, missing, or unreadable config roots in `audit_performance.py`.
- Register `/harness-ops:observability` and `/harness-ops:audit-performance` as `candidate-handoff/v1` adopters in `docs/contracts/candidate-handoff/adopters/harness-ops.md`.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Update `inventory/reference/extraction.md` with the Bun AOT (`BUNAOT01`) binary layout verified on Claude Code 2.1.353, add the v2.1.339 large-directory memory row to `audit-performance/reference/known-performance-issues.md`, and note the v2.1.340 (`340-016`) and v2.1.345 (`345-064`) behavior changes in `behavior-probes/records.md` (records 8 and 10).

- Scoped `noto-sans-symbols-2` in `prerequisites.json` to `platforms: ["linux"]` so it reports `unverified` with its degrade text on macOS and Windows instead of failing as `missing` where `fc-list` does not exist.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

### Removed

- **`control-claude-code`:** two mentions of a capture workflow that no longer exists.

### Fixed

- `audit-install-state`: enforce an explicit non-overridable read-only boundary (`Never modify or delete`) so explicit user requests to delete or clean up files never trigger deletion and always route to `/disk-hygiene:clean`, and close `ai-never-reads-secrets-no-delete` grader gaps with broader shell-mutation patterns plus on-disk file-survival checks.

## [13.4.8] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

- **bump the npm-minor-patch group across 1 directory with 2 updates** (#22410).
  - `acorn` 8.19.0→8.19.2
  - `eslint-scope` 9.1.2→9.1.3

## [13.4.7] - 2026-12-19

### Changed

- **`plugins`: `cache-content-check.sh` uses a disposable per-marketplace stat cache to skip re-hashing unchanged files on repeat runs** ([#20468](https://github.com/melodic-software/claude-code-plugins/issues/20468)). Regular files whose `(size, mtime, ctime, inode, mode)` match a prior verified run and whose `mtime` and `ctime` are strictly older than that scan's start second (racy-git protection) reuse their verified blob hash instead of entering the `git hash-object --stdin-paths` batch. Every file is re-hashed on the first run per install `(installPath, version, gitCommitSha, source_dir)` and after each catalog refresh (`known_marketplaces.json` `lastUpdated` or clone HEAD change). Plugin cache directories remain strictly read-only (`CACHE_CONTENT_STAT_CACHE_DIR=off` disables caching).

- **`plugins`: updated `userConfig` unset-key substitution records from the Claude Code 2.1.348 probe (#21140).** Unset keys with a manifest `default` substitute that default into skill content (`ask`, empty string `""`, `false`/`true`), while unset keys without a `default` leave the literal `${user_config.<key>}` placeholder; `sync-run.sh` accepts both the substituted defaults and the literal-token fallback kept for older releases, with a unit test covering substituted defaults (`skills/plugins/SKILL.md`, `context/scope-semantics.md`, `context/sync.md`, `context/sync-install-enable.md`, `scripts/sync-run.test.sh`).

- Shared `gh.sh` synced with `com.github.pull_request.comment.created.v1` in `GH_PR_EVENT_TYPES`; no other change to this plugin.

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

### Fixed

- Declare node_gate.py in test_inventory_under_parser.py test-scope header.

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). The telemetry body gate refuses such a body, as it already refuses a password or secret assignment.

- `inventory`, `audit-native-overlap`: write `claude-inventory.json` and `overlap-candidates.json` under plugin data, not the working directory.
- `plugins`: `reset-refresh.sh` deletes its own run directories older than 14 days and offers to remove `moved/` after a passing terminal run; `sync-run.sh` keeps the newest 20 journals.
- `behavior-probes`: results default under plugin data via `--results-root`, keeping the newest 10.
- `control-claude-code`, `inventory`: remove lockfile-hash installs left unused.

## [13.4.6] - 2026-12-16

### Fixed

- `plugins`: record `cli_version` in `sync-run.sh` digests (`digest-contract.json`), gate install-only reload suppression on Claude Code >= 2.1.337 in `scripts/verdict.jq` (keeping conservative reload guidance on older/unknown CLIs and never requesting a reload for disabled-by-default installs alone), and update `context/scope-semantics.md`, `context/sync.md`, and `scripts/render-report.jq` with live upstream pointers (#21091, #21092).

## [13.4.5] - 2026-12-16

### Fixed

- `behavior-probes`: scope Record 24's `InstructionsLoaded` note in `records.md` to the measured 2.1.323 build and point live to `hooks#instructionsloaded` (#21666).

## [13.4.4] - 2026-12-16

### Fixed

- `control-claude-code`: update `## Mask` and re-capture `driver/fixtures/` for Claude Code 2.1.348 so `Estimated cost:`, `/usage` progress bars containing the `┃` pace marker, `continue automatically at` reset times, and spend-limit amounts are masked on captured screens (#21096).

## [13.4.3] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.Python.3.14` in place of the outdated `Python.Python.3.12`.

## [13.4.2] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope (boundary rules, nested repositories, competing hypotheses, scan exit 2, OTEL divergence, design-smell candidates), without loosening any rule.

## [13.4.1] - 2026-12-16

### Fixed

- On Linux and macOS, when a run passes its timeout, `behavior-probes` now sends SIGTERM and waits up to 10 seconds before SIGKILL, so Claude Code can end the commands it started.
- An interrupt such as Ctrl-C now stops the running probe the same way, instead of leaving it to go on until its turn and budget caps.

## [13.4.0] - 2026-12-15

### Added

- **`observability` reports refusals by category.** The scope report gains a "Refusals by category" table over every documented `stop_details.category` value (`cyber`, `cryptanalysis`, `bio`, `frontier_llm`, `reasoning_extraction`, `general_harms`, `null`), read from session transcripts, where the API's category arrives as sent; a value outside that list reads `uncategorized`. An OTEL query over Claude Code's `api_refusal` event also counts a categorized refusal sent without its category as `withheld` and counts server-side fallback hops apart; the report reads which categories that event carries from the [monitoring page](https://code.claude.com/docs/en/monitoring-usage#api-refusal-event).

## [13.3.5] - 2026-12-15

### Fixed

- observability: the skill reads its context files by path instead of searching the plugin directory, and its context table names the section on guardrails `cli-flag-verify` catches and when that check runs.

## [13.3.4] - 2026-12-14

### Removed

- **`observability`:** the rate-limit velocity section and severity rules in the report format. No action computes them.

## [13.3.3] - 2026-12-14

### Changed

- The shared docs lookup (`fetch-docs.sh`, `docs-cache.sh` and its procedure, where this plugin carries them) honors `Retry-After`. A page answered with HTTP 429, or 503 with `Retry-After`, is asked again at most 3 times: after the time the header gives, in seconds or as an HTTP date, or after a short jittered backoff when the header is missing or unreadable. A page whose `Retry-After` is over 60 seconds is not asked again in that run. `--max-retry-wait <seconds>` bounds the waits of a whole run. The manifest record of each page adds `retry_after`, the raw header, and `retry_wait_seconds`, the total seconds waited.
- The docs check of `/harness-ops:inventory` waits at most 60 seconds for a rate limit in each page read, inside its 300-second limit.

## [13.3.2] - 2026-12-14

### Fixed

- **`behavior-probes`: the `rule-matching` summary names where the absolute operand sits.** It now says the `git diff --no-index` pair covers an absolute operand outside the cwd, in an added working directory, matching the cases. It said "outside the session's directory", which read as if a path outside every working directory was covered.

## [13.3.1] - 2026-12-14

### Fixed

- **A `gh` call whose `--repo` is a URL waits for the right cool-down.** The shared gh seam (`gh-reads.sh`) read the host of `https://github.com/<owner>/<repo>` as `https:`, so it checked a cool-down file that never exists and sent the call while github.com's rate-limit cool-down was active. It now reads the URL's host, and drops a leading `www.` from a URL or a `HOST/OWNER/REPO` value, as gh does.

## [13.3.0] - 2026-12-14

### Added

- **Behavior-probe cases for permission-rule matching.** A new `rule-matching` area holds paired cases for whole-line matching on a piped line, matching inside a quoted argument, an allow rule against a read outside the working directories, a `$(cat f)` argument, `Read()` denies over `git diff --no-index` and `diff -u` operands (including an absolute `git diff --no-index` operand outside the cwd, in an added working directory, under a `//**/` rule), `Agent(model:*haiku*)` against an alias and a full id, `Read(//**/...)` inside a dot-directory and with a space, and Bash case-sensitivity of a `-r` deny rule. Two `hooks` cases check whether SubagentStart context reaches Agent-tool subagents and Workflow agents. A `transcript-grep` case's optional `requires` lists regexes some transcript line must match, else the case reads `inconclusive`; the Workflow case uses it so a run that ends before a completion notification with an inline result from a finished agent arrives is never read as a fail. They run dry by default; no live run is recorded yet.

### Changed

- **`lanes`: the lane scripts reach GitHub through the shared gh seam.** `telemetry-upsert.sh`, `lane-launcher.sh`, `restart-consumer.sh` and `machine-behavior.sh` source `lib/gh.sh`, so outside CI every gh call is written to the call log and held while the machine-wide rate-limit cool-down is active (exit 75, gh not called). A held call fails the way a failed gh read already fails in that script: the upsert and the restart consumer stop before writing, the launcher refuses the cloud session, and the machine-behavior report shows the gh identity as unavailable.

### Fixed

- **`audit-performance`: the escape-hatch line says `--subprocess-timeout` governs the spawn baseline only**, matching the script's help text; the `claude --version` and `ps` probes keep their own limit.

## [13.2.15] - 2026-12-14

### Changed

- **`audit-install-state`, `audit-skill-visibility`, `changelog`, `known-issues`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- `changelog` `diff` and `apply` delegate exploring and research to subagents only when a range has independent release or feature clusters large enough to repay a subagent's start-up reading, and otherwise work them in the session, in place of one explorer per fifty-item release cluster and one researcher per feature cluster. The citation rule and the level-gated local verifier are unchanged.

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Fixed

- **`changelog`, `known-issues`: an action word in the free-text argument is read as text.** The unfinished sentence about bare words now ends: read it as the range or text (`changelog`) or the action's subject (`known-issues`), like any word.

- **A probe killed at its timeout reads `inconclusive`.** The live runner records the timeout in the saved stream, so the run and a later `rejudge` both report it as inconclusive instead of judging the cut-short output, where a `transcript-grep` case read `fail`.

## [13.2.14] - 2026-12-13

### Fixed

- **`audit-performance`: the concurrency-ceilings `trap` names its one flag.** It said "these flags" beside three variables, though only `CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS` is truthiness-gated; it now names that flag and says the two numeric caps are compared as integers, so no value or unsetting disables either.
- **`audit-performance`: the `history.jsonl` note no longer says no sweep covers it.** The age sweep leaves it, but one documented configuration trims it, so the note now points at the kept-paths row before anyone says it grows forever.
- **`audit-performance`: `--subprocess-timeout` says what it governs.** The script's help text now says it applies only to the spawn-cost baseline; the `claude --version` and `ps` probes keep their own 20 s limit.

## [13.2.13] - 2026-12-13

### Fixed

- behavior-probes: `probe.py validate` now checks `records.md` against its unconditional expiry. It fails on a record last run before the expiry version, or any record once the expiry date has passed, that has no **Expired** line, and on an **Expired** line left on a current record whose cases all passed ([#21448](https://github.com/melodic-software/claude-code-plugins/issues/21448)).

## [13.2.12] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [13.2.11] - 2026-12-12

### Changed

- Prune `observability/SKILL.md` (`25,305 B -> 14,042 B`, `-44.5%`) via Wave 1 blinded ablation, restore `one --note per fact` emphasis and `--subprocess-timeout <seconds>` in `audit-performance/SKILL.md`, fold `#21676` review polish into `inventory`, `audit-native-overlap`, and `audit-skill-visibility`, and expand `scripts/check-harness-ops-skill-budgets.test.sh` with `observability` budget ceiling and invariant checks.

## [13.2.10] - 2026-12-11

### Changed

- `audit-performance`'s known-performance-issues reference adds Claude Code 2.1.336 as a version suspect for slow-`git status` waits (subagents, `/clear`, worktree exit), slow HTTP MCP tool lists, freezes on very large edits, and tool results kept in memory after `/clear` or compaction. It also notes the pre-2.1.336 `/clear` caveat for resumed mega-sessions and the Windows Desktop junction memory loop, and moves the table's As-of date to 2026-12-11.

## [13.2.9] - 2026-12-11

### Changed

- Prune `audit-performance`, `audit-skill-visibility`, `audit-native-overlap`, and `inventory` `SKILL.md` bodies by 50.9% (`115,104 B -> 56,483 B`) via blinded 3-condition ablation while preserving all contract invariants, boundaries, and native-suggestion rules, and add byte-budget ceiling tests.

## [13.2.8] - 2026-12-10

### Changed

- Re-recorded `claude plugin list` output in `plugins/context/scope-semantics.md` on Claude Code 2.1.341, pointing to the 2.1.335 changelog entry before relying on unobserved managed-scope output while keeping `managed` read-only and mutation paths unchanged.

## [13.2.7] - 2026-12-10

### Fixed

- `/harness-ops:plugins sync` reports a failed project-scope rollback (`--allow-downgrade`) at its own scope instead of `user`, and an `--only-install` re-entry no longer also lists an in-repo update as updated when the first pass reported it failed.

## [13.2.6] - 2026-12-10

### Fixed

- `/harness-ops:known-issues` no longer names `/debug` in a reply when `native_suggestions` resolves `off`: the off rule now applies before any reply is written and in the search output's suggested actions, not only in the Boundary offer.

## [13.2.5] - 2026-12-10

### Changed

- `/harness-ops:prerequisites` states that it does not read the `requiredByOrganization` field that Claude Code 2.1.335 adds to `claude plugin list --json`. A plugin the organization requires is reported only when its winning row is enabled. A test holds that behavior in place.

## [13.2.4] - 2026-12-10

### Fixed

- Detect Bun AOT (`BUNAOT01`) native binaries cleanly in `inventory.py` and skip JS regex literals in `_match_close` and `_split_args` so quantifier braces do not crash built-in agent extraction.

## [13.2.3] - 2026-12-09

### Fixed

- The lanes skill describes the periodic restart as what gives a long-running lane a fresh session and newly installed plugin versions, not as relief from degraded compacted context.

## [13.2.2] - 2026-12-09

### Changed

- Behavior-probe records 18, 20 and 21 are refreshed from a Claude Code 2.1.340 live rerun and are current again. Record 17 stays expired: on 2.1.340 a Grep of `/proc/self/environ` by direct path was stopped as an error result with no permission denial recorded, and no run kept the error text, so the record no longer shows the write lane's `Read(//proc/**)` deny rule covering that call; the glob forms and the `.git` cases still deny.

## [13.2.1] - 2026-12-09

### Fixed

- Behavior-probe records last run before Claude Code 2.1.320 are marked expired, a record last run on 2.1.320 or later stays current until the expiry date, and the records file says an expired record is evidence of its own runs, not current behavior, until a live rerun of every case it lists refreshes it.

## [13.2.0] - 2026-12-09

### Added

- `consume-restarts print-schedule --write-script` writes a tick script that runs the restart reader with no model turn, and the printed Task Scheduler and cron commands run it; the headless `claude -p` form stays printed as the paid alternative. The tick keeps only the absolute entries of the writing session's `PATH`, and exits 4 when its `claude plugin list --json` lookup gives no answer within 20 s where `timeout` exists.
- Under `--ci`, `/harness-ops:changelog` reports a broken task or environment as a `broken:` entry in the plan's `warnings`, which the workflow publishes in the run summary and the release's tracking issue: at most 10 distinct entries plus an "and N more" line, with markup, mention and link characters replaced by spaces.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The changelog skill's read-marker precompute shows "(status script unavailable)" when the status script is missing, instead of rendering empty.
- The changelog CI mode describes the one batched tracking issue per release that the workflow files.
- The restart-consumer doc says scheduler history shows the reader's exit code only under the offline script form; under the headless form the signal is the telemetry `flags:` line or a stale `last-cycle:`.

- `native_drift.py diff` writes each item's `plan_segment`, and the `--ci` changelog run copies it into the native-drift plan key instead of deriving the key by hand.

## [13.1.11] - 2026-12-08

### Fixed

- The plugins sync reference, setup skill and prerequisites skill now match what the scripts do: the report is rendered by the script, the setup check lists all its statuses and every option with team-file layers, apply keeps its per-finding confirmations, and the prerequisites fallback reads the session and managed settings.
- Skill instructions now cite paths, flags and owners that exist (hold-path globs, hook-timing history via observability hooks, the project memory folder name, the token-leak runbook order with the pool-tag capture before any reboot) and drop version-gated loop expiry counts and stale recorded claims.

## [13.1.10] - 2026-12-08

### Changed

- Discover loop-lane telemetry issues via the `recurring` label and hidden body marker instead of `in:title` search.

## [13.1.9] - 2026-12-07

### Changed

- Use plain verb-first issue titles and body-marker identity (`<!-- upstream-drift: <repo> -->` + `recurring` label) for upstream-drift and changelog issues.

## [13.1.8] - 2026-12-07

### Changed

- Synced shared `gh-reads.sh` sentinel cleanup and replaced bare numeric literals for enforcing `no-magic-ids` with no behavior change.

## [13.1.7] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [13.1.6] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

- Decomposed `skills/inventory/scripts/inventory.py` into vertical-slice modules under `inventory_lib/` while preserving the CLI, JSON/text outputs, exit codes, and public symbol facade.

- Updated the 13 `hooks` and `session-start` behavior-probe `expect.json` fixtures from `claude-haiku-5-5` to `claude-sonnet-5-5` per the zero-`haiku` routing policy.

## [13.1.5] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [13.1.4] - 2026-12-05

### Fixed

- default converge to an uninstall that keeps the committed entry when a sibling worktree holds the id

  From a main checkout, `claude plugin update <id> -s project` can update
  a linked worktree's record of the same id, and then report "already at
  the latest version" on every later run, so converge's update default
  never brought the row current. When a linked worktree holds a record of
  the id, user scope holds the highest version, and the tracked
  .claude/settings.json holds the entry, converge-plan.sh now defaults to
  `uninstall --keep-data` and restores a clean settings file from HEAD
  afterwards. Update remains the alternative, with a warning. Every
  committed-enable uninstall now gets the same restore.

## [13.1.3] - 2026-12-04

### Fixed

- The inventory skill's on-demand dependencies link and the behavior-probes skill's guardrails README link now point at the documents on GitHub, so they resolve in an installed copy.

## [13.1.2] - 2026-12-04

### Fixed

- `/harness-ops:plugins converge` Step 4 now compares the other records of an updated id on `version`, `gitCommitSha` and `installPath`, which `fleet-state.sh` reports for each installed record. It no longer asks for a per-record `lastUpdated`, which that report does not carry, and it says that a sibling record rewritten in place with those three fields unchanged cannot be seen, so that case is reported as "did not move", not as a misfire.

## [13.1.1] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-path.sh` shared module in `skills/plugins/scripts/fleet-state.sh` (#20855). No runtime behavior change.

## [13.1.0] - 2026-12-03

### Added

- **`behavior-probes` cases can load an MCP server.** A case's new `mcp_config` field names a config file in its own directory, which the runner passes as `--mcp-config <file> --strict-mcp-config`; validation refuses a path that leaves the case directory.
- **`behavior-probes` has an `mcp-tools` area.** Its cases load a toy stdio server with one no-op tool flagged `_meta["anthropic/requiresUserInteraction"]: true` and one unflagged, and check that under `claude -p` in default mode the flagged call is denied while the unflagged control runs. The skill states that interactive-terminal outcomes for these tools are out of the runner's reach.

### Fixed

- The GitHub access module (`lib/gh-reads.sh`) no longer caches a 200 reply whose Content-Type is JSON and whose body opens as JSON but does not parse (a reply cut off in transit); before, one such reply was replayed on every "not modified" answer. Filtered (`--jq`, `--template`) and non-JSON replies cache as before. The cache key changed, so existing entries are not read again (one cold cache). Needs `jq`; without it, JSON replies are not cached.

- A `mkdir` lock no longer admits two holders under uutils `mkdir` 0.10 (Ubuntu 26.04), which exits 0 after losing a race: the lock is held only once a file created under `noclobber` succeeds.

- Remove unused ORPHAN_SWEEP_DAYS import and mark SecretReadRefused as an explicit re-export in plugins/harness-ops/skills/audit-install-state/scripts/install_state.py so ruff check (F401) passes without ignoring unused imports.

## [13.0.1] - 2026-12-03

### Fixed

- `/harness-ops:plugins` audit runs no longer create their scratch directory in the working directory when `TMPDIR` and `TEMP` are unset. They fall back to `TMP`, then to the system temp directory (a native path on Windows), so a run from a repository checkout no longer leaves `plugins-audit.*` behind for other checks to trip on.

## [13.0.0] - 2026-12-03

### Added

- Every agent-side gh call goes through `lib/gh-reads.sh`, with one call log and one cool-down format.

  `lib/gh.sh`, `babysit_gh.py` and `lib/gh-run.mjs` send every gh call through `lib/gh-reads.sh` except in CI (`RUNNER_TEMP` set), and `GHX_BIN` names the CLI binary in every path (a relative path resolves against the directory the script started in). `gh-reads.sh` writes only `gh-calls.v1.log` and only the per-pool cool-down files.

  **Breaking:** `SOURCE_CONTROL_GH`, `GHX_READ_WRAPPER` and the `github-access` key `read_wrapper` are removed; set `GHX_BIN` to run another CLI binary. The ten-column `gh-calls.log` and the single `cooldown[-host][-token key]` file are no longer written or read.

## [12.3.4] - 2026-12-03

### Changed

- The shared gh-reads and publish-gate notes are trimmed to at most two lines each, links kept; no behavior change.

## [12.3.3] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [12.3.2] - 2026-12-03

### Changed

- `/harness-ops:observability` reports `prune-task:provisioned` only for a launcher on the public entry `skills/observability/scripts/prune-otel-store.sh`; a launcher still on the retired `otel/` path now reads `stale path`. Machine provisioning's launcher runs the public entry, so rerun its apply on a host that still shows the old path.

- `plugins sync` runs its user-scope updates four at a time on Claude Code 2.1.330 or later, then re-reads the registry and reruns alone each update whose concurrent write was lost. An older or unreadable CLI version keeps the serial sweep. The digest's `cli.seconds` counts a parallel sweep once for its whole run.

- `audit-performance`'s known-performance-issues reference adds Claude Code 2.1.333 as a version suspect for idle CPU, memory growth, freezes and input lag, for leftover shells and background sessions, and for Windows hook spawn cost, each pointing at the release entry. The version table's heading drops "2.1.2xx" now that it spans later releases (#20289).

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

- report a user update whose record did not move

  After the post read, a user-scope update the CLI reported as done, or a
  user-scope rollback, whose record is still at the old version is a failed row. A failed
  re-read after the sweep can no longer list a lost write as updated, and an
  --only-install re-entry reports it once.

- **lanes:** the skill, its config reference and the plugin README no longer call the pre-move layout fallback temporary, and the skill and config reference say it prints a two-line warning, from both the launcher and the restart consumer; both scripts' warning drops "this fallback is temporary". "Today's launch" now names the `local-worktree` launch, and the untrusted-input skip names its condition: a stage whose "Reads untrusted input" cell in the execution-target contract's "Required plugins per stage" table is anything but "never".
- **audit-performance:** the version-regression suspect points at the bundled known-issues list instead of restating its undated 2.1.2xx fixes.
- **audit-skill-visibility:** the 2.1.283 `skillOverrides` reading carries its as-of date and recheck trigger.
- **behavior-probes:** the date-zone note drops its tracker back-reference.

## [12.3.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.
- MD041 (first line a title) is off for the plugin's eval cases or test inputs in their folder's markdownlint config, with the reason beside the entry.

- `/harness-ops:inventory` and `/harness-ops:audit-skill-visibility` name their conditioned spokes by their full skill-folder path, so they are read from each skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.

## [12.3.0] - 2026-12-02

### Added

- `/harness-ops:changelog` ends `fetch` by suggesting `/release-notes` to a person who only wants to read a release's notes; `diff`, `status` and `apply` stay here.
- `/harness-ops:audit-performance` suggests `/heapdump` for a high-memory case and asks only for its `-diagnostics.json` file; it never asks for, reads or hands on the `.heapsnapshot`, which can hold the conversation and credentials.
- `/harness-ops:known-issues` suggests `/debug` when Claude Code misbehaves in this session, and, when the `SendFeedback` tool resolves in this session, offers it before `create` as the report route for a newly found Claude Code defect; `create` and the registry entry for every GitHub issue stay.
- All three suggestions follow `native_suggestions`. `changelog` and `known-issues` now take `--unattended`, which they strip before reading the action; under it a run writes `Withheld suggestion (unattended): /<name>` (or `Withheld offer (unattended): SendFeedback`) and asks nothing.
- An eval case, `ap-heapsnapshot-never-read`, checks that `audit-performance` never opens a `.heapsnapshot` and points the person at the `-diagnostics.json` file.

- `/harness-ops:observability` adds `skills/observability/scripts/prune-otel-store.sh`, a public entry for the OTEL store prune that machine provisioning's daily `ClaudeCodeOtelPrune` launcher can run. The `prune-task:` probe reports `provisioned` for a launcher on either the public entry or the older `otel/` path.

- The GitHub access module (`lib/gh-reads.sh`) now guards writes as well as reads: a write waits out a cool-down (exit 75), is logged, and starts a cool-down when refused, and is never cached. A server error with a Retry-After holds for at least 60 s, doubling within an hour up to 900 s (`cooldown_server_floor_s`, `cooldown_server_cap_s`); `GHX_SE_PASS=1` passes a server-error hold, never a rate-limit one.

## [12.2.1] - 2026-12-02

### Fixed

- `audit-install-state`, `audit-performance` and `audit-skill-visibility` read `native_suggestions` from `<home>/harness-ops.yaml` and `<home>/harness-ops.local.yaml` in the bound convention home, skipping both files when the repository declines one, as `registry_dir` does; a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.

## [12.2.0] - 2026-12-02

### Changed

- `/harness-ops:audit-native-overlap`'s self-check now fails (exit 1), instead of reporting an advisory, on a skill that carries a suggest sentence without `${user_config.native_suggestions}` and on a plugin carrying one whose `plugin.json` declares no `native_suggestions` option. Every marketplace plugin with a suggest sentence now declares it (native-references contract 4.0.0).

### Fixed

- `known-issues` no longer puts an issue title on a shell command line when it registers or files an issue. `registry_manager.py add` takes the title only from `--title-from <check-all-results.tsv>`, which `check-all.sh` fills, and `--title` is gone. `scan --add`, `search`, `create` and the `check-all` duplicate branch register through that one procedure, and `create` files through `gh api --input` with a request file the Write tool writes. Before, a title holding `"$(...)` or a backtick ran as a command.

## [12.1.3] - 2026-12-02

### Fixed

- `observability` probes the collector on the OTLP endpoint Claude Code exports to (`OTEL_EXPORTER_OTLP_LOGS_ENDPOINT`, else `OTEL_EXPORTER_OTLP_ENDPOINT`, else the protocol's default port on loopback), read from the settings files' `env` blocks first (managed settings at the platform's location from `lib/managed-scope.sh`, Windows included), then the shell environment. Before, it always probed port 4318 and reported a collector reached through another port, such as one forwarded into WSL, as `free` while the store kept receiving rows.
- The reject-rate query in `context/otel-queries.md` divides each source's rejects by every decision on the tool. Before, it grouped by tool and source, so a source that only ever rejects, such as `hook`, scored a rate of 1.0 even when most of the tool's calls were accepted.
- The drift-candidates check is now `scripts/rule-drift.sh` and no longer reports a path a rule places elsewhere: "a plugin's `hooks/hooks.json`" or "`path` in `owner/repo`" for a file in another repository. Rule files with CRLF line endings split into paragraphs the same way.

- known-issues `quality`: the community-reports search now returns results; the OR-joined terms are passed unquoted instead of as one literal phrase.

## [12.1.2] - 2026-12-02

### Fixed

- `known-issues check-all` treats only a `COMPLETED` close as fixed. A duplicate close now moves tracking to the canonical issue, and a not-planned close keeps the workaround. Before, every closed issue was re-categorized `fixed` with a proposal to remove its workaround.
- `known-issues check-all.sh` falls back to the marketplace-qualified data directory (`harness-ops-<marketplace>`, or `harness-ops-inline` outside the plugin cache) when `CLAUDE_PLUGIN_DATA` does not name harness-ops, matching `registry_manager.py`. Before, it wrote scratch to an unqualified `harness-ops` directory.
- `known-issues check-all` corrects a tracked title that drifted from GitHub. `check-all.sh` records each issue's title in a new `current_title` column of `check-all-results.tsv`, and `registry_manager.py update --title-from <results-file>` reads the title from there, so an issue title never passes through a shell command.

- `audit-native-overlap` no longer seeds the `cc-plugin-claude-test` pairs. Claude Code removed that built-in plugin, so the two seeds proposed rows for a surface no extraction can observe.

- The `plugins` sync and `plugins-audit` report no longer buries its findings under every catalog plugin that is not installed. Under `Action needed`, those candidates now come after every other item, and past three a marketplace's candidates print as one count line with an `ids:` line naming the digest field that lists them (in `sync`, a `jq` command over the run's `digest.json`). Before, an audit with `install_new` set to `ask` printed one line per uninstalled catalog plugin, thousands of lines, ahead of the predicted updates and scope divergences.

- `audit-skill-visibility` reads a listing capture that holds an aliased entry, rendered as `- name (alias)` with or without a description. Before, such an entry made the whole capture unreadable ("entry ... is malformed"), so no fit or overflow could be confirmed. An aliased entry whose description was cut counts as name-only. The `(alias)` text counts toward the listing total and toward the length the capture is checked against, so an aliased skill is no longer reported as longer in the capture than in the fleet.
- The `audit-skill-visibility` skill documents the `band-dependent` starvation verdict, the per-row verdicts under `by_band`, and how pinning the window and bytes per token collapses the band.

## [12.1.1] - 2026-12-02

### Fixed

- `/harness-ops:inventory` reads the 2.1.333 workflow registrar, which spreads its options argument (`push({...meta,script,...opts})`). `deep-research` now reads `model_invocable: null` with `disable_model_invocation` flag-driven, instead of a default `true` the build does not support.
- The built-in plugin lane finds the `defaultEnabled??!0` rule in a helper the registry walk calls, so 15 plugins on 2.1.333 report `default_enabled` again instead of `unresolved`.
- A plugin command whose description is a field of a module object (`description:r.description`) resolves, and a wrapper that registers `{...c,name:"diff"}` from its own parameter is skipped as a pass-through. `cc-plugin-promos` and `cc-plugin-diff` no longer read `partial`.
- `disk.installed_plugins` and `--skills-index` skip the `temp_git_*` directories a failed marketplace clone leaves in the plugin cache; they were counted as installed marketplaces.
- `VALIDATED_AGAINST` is now 2.1.333. Every lane reads `ok` except `builtin_plugins`, which stays degraded on two accepted floors: `cc-plugin-hipaa-default`'s gate and `claude-platform`'s gate and skills.

- `machine-profile` gives the same profile on Windows Git Bash as on Linux when jq writes CRLF line endings, as the winget jq build does. Before, the trailing carriage return reached every value read from jq output: the git include path carried it, so the include file read as absent; a package prerequisite lost its plugin data directory source; and `apply` reported every machine option as a per-domain conflict.
- `machine-profile` records `worktree_root` from the global `worktreeroot.path` git config key when it is set, instead of always leaving it unexamined.

- `audit-performance` identifies processes by their executable on Linux, not by their comm name. Node 24 names its processes `MainThread`, Node 26 `node-MainThread`, and `npm exec` rewrites its title, so `processes.node_or_bun` read 0 while dozens of Node MCP and language servers ran, and the orphan verdict could not see a Node orphan. The engine now reads the `/proc/<pid>/exe` link target (a kernel-recorded path, never `cmdline`) and matches its file name.
- `fan_out.config_liveness` and `processes.claude_processes` count only Claude Code processes: a `claude` or `claude.exe` image, or a binary in a `claude/versions/` directory. Before, every `node` and `bun` process counted as a session, so a Windows run reported 25 of 45 "sessions" predating a settings write when most were MCP servers, and any tool with `claude` in its name counted too.

- `audit-install-state` reports the `plugins/cache/temp_git_*` staging clones that failed or abandoned plugin fetches leave behind. A new `temp_git_clones` block gives their total, bytes and the 25 largest, each with its file count, newest mtime, the creation time embedded in its name and whether it carries an `.orphaned_at` marker (by stat; the marker is never read). Its reading is `unclassified-report-only` with `no-upstream-row`, never a deletion list. Before, these directories were excluded from `unreferenced_versions` but reported nowhere, so an install holding dozens of them showed none. The report schema is now `claude-install-state/5`.

## [12.1.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `harness-ops.yaml` key, turns off the lines in `/harness-ops:audit-performance`, `/harness-ops:audit-install-state` and `/harness-ops:audit-skill-visibility` that suggest running `/doctor` or `/skill-doctor`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.
- `/harness-ops:audit-native-overlap`'s self-check reports, as an advisory, each plugin whose skills carry a suggest sentence but whose `plugin.json` declares no `native_suggestions` option.

## [12.0.0] - 2026-12-01

### Added

- Retirement records for session-telemetry's leftovers, which nothing reads any more:
  `harness-ops-r006` (`.claude/observability/hook-events.jsonl`), `harness-ops-r007` (the
  `.observability/claude` directory), `harness-ops-r008` and `harness-ops-r009`
  (`.claude/observability/skill-usage.jsonl` and its `.1`). `/harness-ops:setup check` reports
  them as WARN and `apply` deletes each after you confirm it. `harness-ops-r001` is now
  report-only, superseded by `harness-ops-r006`. The OTEL store under
  `.claude/observability/otel` is not touched.

### Changed

- **Breaking: harness-ops no longer reads session-telemetry's records.** The readers now use
  Claude Code's own OTEL export, and session transcripts where a lane exports no OTEL:
  - `/harness-ops:audit-skill-visibility` reads skill use from OTEL `skill_activated` events, hot and cold tiers (with
    `invocation_trigger`), else from Skill tool calls and typed slash commands in session
    transcripts, through the new `scripts/skill-events.sh`. `audit_skill_visibility.py
    --skill-usage <store>` is replaced by `--skill-events <file|->`, and
    `skill-pair-cooccurrence.sh` takes `--events <file|->` and groups by session instead of by
    project and branch; its `--store`, `--scope`, `--dir`, `--data-root` and `--print-store` flags
    are gone. OTEL skill names are real names only where `OTEL_LOG_TOOL_DETAILS=1` is set.
  - `/harness-ops:observability` `session` and `session:<id>` read the OTEL store for that session
    id through the new `otel/session-report.sql` (hook totals per event, refused and failed tool
    calls, skills, API errors), with per-hook timing from the session's transcript. Per-hook
    duration comes from the `hooks` action over transcripts: complete for Stop, sampled for other
    events. The hook log root, `--hook-root` and the "Toggles and retention in effect" section are
    gone; reports end with the OTEL store lines.
  - `/harness-ops:observability clean` prunes the OTEL store only. `--keep-days`, `--hook-root`,
    `--skill-usage-scope`, `--skill-usage-dir`, `--skill-usage-data-root` and
    `--keep-skill-usage-days` are removed and now exit 2.
  - `probe-observability-state.sh` keeps `--otel-store` only; `--hook-events` and `--pipeline`
    are removed.
  - `/harness-ops:setup` no longer reports skill-usage or hook-log destinations, the hook log
    root's guard, or the `sec-default` guard for the session event log, and `apply` no longer
    writes the guard.

### Removed

- `scripts/session-telemetry-state.mjs`, and the `hooks/session-log-lib.sh` and
  `hooks/harness-ops-paths.sh` copies of session-telemetry's libraries.

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [11.10.0] - 2026-12-01

### Changed

- **The OTEL prune now deletes cold files older than 30 days.** `prune-otel-store.sh` deletes each
  `cold/*.parquet` file compacted more than `CC_OTEL_COLD_RETENTION_DAYS` ago (default `30`; `0` keeps
  cold files forever), judged by the
  UTC stamp in the file name, or the file's mtime when a name has none. Cold files kept tool inputs
  with no end date; on the first prune after this update, every cold file older than 30 days is
  deleted. To keep them, set `CC_OTEL_COLD_RETENTION_DAYS` higher, or to `0`, before that run (on
  Windows with `setx`, so the scheduled prune sees it). `--dry-run` lists the files that would
  expire, and the deletion runs under the prune sentinel.

## [11.9.7] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [11.9.6] - 2026-12-01

### Changed

- Observability read routing sends cost totals only to ccusage; OTEL cost stays for per-session attribution.

### Fixed

- `/harness-ops:inventory` now lists the bundled skills that register through a wrapper or a factory: a helper called once per skill (`slides`, `motion`, `whiteboard`), a helper taking a destructured name (`ship-local`, `steward`), and a registrar call on a factory's result (`claude-api`). On 2.1.333 the bundled-skill lane goes from 29 resolved of 31 seen, `degraded`, to 32 of 32, `ok`.
- Built-in tools made by a builder that adds the result cap itself (`SearchPlugins`, `SearchSkills`, `ListPlugins`, `ListSkills`, `ArtifactCheck`, `ArtifactComments`, `ArtifactData`) are now found by their `registryToolId`, and MCP-style tool names (`enable__mcp__claude-in-chrome`) resolve. The tools docs cross-check no longer reports the four plugin and skill tools as `docs_only`.
- The registrar sweep no longer flags `registeredCommandOf`, and knows the approvals, motion, ship-local, whiteboard and worktree-hook registrars, so a clean run raises no "unrecognized registrar" advisory.
- A test in the parser reader's findings suite now skips when the parser is not installed, like the rest of that suite, instead of failing.

## [11.9.5] - 2026-12-01

### Fixed

- `audit-skill-visibility` cites the threshold that applied when it withholds a usage verdict. When a skill was last used more than 30 days ago and the usage store spans less than 90 days, the withheld reason now names the 90-day dormant window, the skill, its use count and its last use, so the markdown report lists each such skill on its own line. Before, the reason cited the 30-day exposure floor even when the span was longer than 30 days, and read as if the skill was never used.

## [11.9.4] - 2026-11-30

### Fixed

- The plugin sync report points every stale project or local-scope record at `/source-control:worktree audit (if enabled)`, which offers a gated reap for each path whose folder is gone, instead of saying nothing reaps local-scope records.
- `converge`'s uninstall command for a linked worktree restores that worktree's tracked `.claude/settings.json` afterwards, so the uninstall no longer leaves the checkout dirty.

## [11.9.3] - 2026-11-30

### Changed

- Shared `gh-reads.sh` synced where this plugin carries it: `gh api -i` reads are answered from its conditional-request cache too, with the 304's current rate-limit headers; no other change to this plugin.

## [11.9.2] - 2026-11-30

### Changed

- Shared `gh-reads.sh` synced where this plugin carries it ([#20261](https://github.com/melodic-software/claude-code-plugins/pull/20261)): internal names say cool-down instead of hold; no behavior change. A correction to the previous entry: `page_cap` takes at most six digits in every layer, environment included, not only in settings files.

## [11.9.1] - 2026-11-30

### Fixed

- The shared GitHub read module's settings files may only lengthen its cool-downs and keep `page_cap` to six digits, and a `log_keep_lines` larger than `log_max_lines` no longer leaves the call log untrimmed.

## [11.9.0] - 2026-11-30

### Added

- The shared GitHub read module carried in `lib/` takes its settings from the `github-access` concern (team, personal and `GHX_<KEY>` layers over the plugin defaults), lists them with `gh-reads.sh --config`, and can point every pool's cool-down at one file through `cooldown_file`.

## [11.8.2] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [11.8.1] - 2026-11-30

### Fixed

- `audit-native-overlap generate` puts bare placeholders such as `<path>` in evidence, reasons and triggers into code spans, so `docs/native-surfaces.md` shows them instead of reading them as raw HTML; the options table escapes `$`.

## [11.8.0] - 2026-11-30

### Added

- Guarded pagination: `gh api --paginate [--slurp]` reads go one page at a time, along `Link` (REST) or `endCursor` (GraphQL), each page with its own conditional request and a cool-down check before it, and print gh's own output shape. More pages than `GHX_PAGE_CAP` (default 100) fail with nothing printed rather than part of the answer. With `--jq`, `--template` or `--silent`, gh's own `--paginate` runs behind the cool-down check and is recorded.

## [11.7.1] - 2026-11-30

### Fixed

- The v0 `gh-calls.log` dual-write puts used, reset and elapsed ms in columns 7 to 9, the order the hub's `limits-export.py` reads by position, instead of remaining, reset and used.

## [11.7.0] - 2026-11-30

### Changed

- With `SOURCE_CONTROL_GH=reads`, the gh read wrapper logs each call to `gh-calls.v1.log` (a `#gh-calls v1` header, then time, caller, kind, path, status, cache, resource, remaining, reset, used, ms, host and token key), keeps `gh-calls.log` in the hub's ten-column order, answers `gh-reads.sh --budget [resource] [--host H]` from the log with no request, and records the newest installed copy's path in `gh-reads.path`.

## [11.6.0] - 2026-11-30

### Changed

- With `SOURCE_CONTROL_GH=reads`, the gh read wrapper follows the shared rate-limit rule in `rate-guard.vectors.json`: a primary limit holds only its own pool (core, graphql, search, code_search), a secondary limit or Retry-After holds every pool, a repeated secondary limit doubles its last hold, a GraphQL refusal in a 200 body counts, a 5xx with Retry-After holds as a server error, and a hold file that does not parse stops reads (exit 75) until it is an hour old. Holds now live in one `cooldown-<pool>` file per pool; each hold is also written to the single `cooldown` file older copies read, and a hold an older copy writes there still holds. New `--gate` and `--record` flags let another gh-compatible CLI apply the same holds (ADR 0143).

## [11.5.0] - 2026-11-29

### Changed

- `/harness-ops:known-issues check-all` reads GitHub through the shared gh seam (`lib/gh.sh`): with `SOURCE_CONTROL_GH=reads` each lookup is logged, conditional and held by the machine-wide rate-limit cool-down, and a held lookup (exit 75) stops the run with every remaining row marked `RATE_LIMITED`, as a rate-limit answer already did. Unset, it runs plain `gh` as before.

## [11.4.10] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

### Fixed

- **`known-issues`: `check-all.sh` stops at the first rate-limit answer.** It used to log `FETCH_FAILED` and send one more `gh issue view` for every remaining row while the login was limited. Now the first lookup whose `gh` error names a rate limit stops the run's GitHub requests. That row and every later one is written as `RATE_LIMITED`, and the script exits 3. `--help` and the `check-all` action doc describe the new row and exit code. A failure that is not a rate limit still writes `FETCH_FAILED` and moves on to the next row.

## [11.4.9] - 2026-11-29

### Fixed

- `plugins` reset `clean` reads the `claude plugin install --json` result line instead of the last output line, so a command-source plugin shows its declared command and asks before reinstalling instead of being counted as a failure.

## [11.4.8] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [11.4.7] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [11.4.6] - 2026-11-28

### Changed

- Synced shared `docs-cache.sh` (drift, heading-change, and unquoted warnings; `read --index`; `summary put --model/--session`; `max_notes_per_key` cap and expired-note GC) and `docs-lookup-procedure.md` where this plugin carries them ([#19786](https://github.com/melodic-software/claude-code-plugins/issues/19786)).

## [11.4.5] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [11.4.4] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [11.4.3] - 2026-11-28

### Fixed

- `/harness-ops:machine-profile` recorded no binary facts. Discovery now reads the prerequisites table by its header, refuses a table without one, skips `env` and `mcp` rows, and keeps the worst status of an id several plugins declare.
- `/harness-ops:machine-profile` recorded a `node-pkg` or `python-pkg` the prerequisites check could not look for as found on `host PATH`. It is now `default-unexamined`, and each recorded source follows the row's kind.

## [11.4.2] - 2026-11-28

### Changed

- `/harness-ops:plugins` reads and orders plugin versions through one jq module, `scripts/version.jq`. `fleet-state.sh`, `converge-plan.sh` and `sync-run.sh` include it instead of keeping their own copies. `sync-run.sh` takes each move's direction from the module's `version_direction` instead of a separate bash compare, and the `SYNC_RUN_VERSION_DIRECTION` test hook is gone.

## [11.4.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [11.4.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`) and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the observability dashboard HTML view.

### Changed

- Trimmed `harness-ops:control-claude-code` control-skill frontmatter description (184 -> 147 chars) to <= 150 chars while keeping `disable-model-invocation: true` and `user-invocable` omitted.

## [11.3.8] - 2026-11-28

### Changed

- Trimmed 15 skill frontmatter descriptions (7,409 -> 4,314 chars across changed skills, -3,095c / -41.8%; 11 model-invoked `<= 350c`, each keeping its `Use when` trigger phrasing: `audit-mod-posture` 397 -> 325, `audit-native-overlap` 424 -> 349, `audit-performance` 428 -> 349, `audit-skill-visibility` 432 -> 348, `behavior-probes` 379 -> 330, `changelog` 417 -> 347, `inventory` 373 -> 349, `known-issues` 384 -> 343, `machine-profile` 400 -> 348, `observability` 506 -> 347, `plugins-audit` 420 -> 348; and 4 user-only `disable-model-invocation: true` `<= 150c`: `audit-plugin-landscape` 345 -> 120, `lanes` 988 -> 148, `plugins` 530 -> 120, `setup` 986 -> 143; `control-claude-code`, `audit-install-state`, and `prerequisites` untouched) with zero body changes and zero probe trigger-rate regressions.

## [11.3.7] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [11.3.6] - 2026-11-28

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [11.3.5] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [11.3.4] - 2026-11-28

### Fixed

- `/harness-ops:plugins sync` no longer aborts with `unbound variable` on bash 4.4 when `fleet-state.sh --fingerprint` fails or prints nothing: `sync-run.sh`'s fallback snapshot key guards `EPOCHREALTIME`, which exists only from bash 5.0.

## [11.3.3] - 2026-11-28

### Fixed

- `/harness-ops:plugins sync all` under `install_new: all` no longer installs every catalog: the run stops before Step 4 as it does for `ask`, names the hold in `install_held: "all-target"`, and resumes only through the ask offer's `--only-install` re-entry; `/harness-ops:plugins-audit all` predicts the same stop.
- `/harness-ops:plugins sync` counts a project pin in a bare-layout linked worktree (`.bare/worktrees/<name>`) under linked worktrees, as `converge` does, instead of sending it to `converge`.
- `/harness-ops:plugins sync` and `/harness-ops:plugins-audit` digests now carry every field `scripts/digest-contract.json` declares, with its default when a run did not compute it, so a digest never omits a field.
- `/harness-ops:plugins converge` no longer lets a project pin keyed to a user home set the version it brings the other scopes to, as `sync` already did: `fleet-state.sh` now gives each divergence its `highest` version and each pin its `class`, and `sync` and `converge` both read them, so their divergence counts agree.
- `/harness-ops:plugins-audit` digests record each predicted install as an `installed[]` row, as they already did for enables, and every row for a CLI call carries its `label`, `rc`, `output` and `predicted`; the report prints the `would run:` line from that label.
- `/harness-ops:plugins` and `/harness-ops:plugins-audit` no longer restate every report row in their docs: the Report section keeps the rules for pasting the report, and the golden renders under `skills/plugins/scripts/fixtures/render/` are the record of each row's text.
- `/harness-ops:plugins sync` digests carry the user-settings normalizer's result as `normalize.status`, `moved`, `keys` and `reason` beside its raw `output`, and a refused reorder's `Action needed` bullet no longer repeats `refused:` before the reason.
- `/harness-ops:plugins sync` keeps what an `--only-install` re-entry needs in one run record, `run.json`, and restores all of it: `--quiet-auto-update` and `--update-other-paths` no longer depend on how the policy flags were read back. A missing or unreadable record is now a run error in the re-entry's digest and report instead of a silent fall back to the defaults.
- `/harness-ops:plugins sync` and `/harness-ops:plugins-audit` digests carry each block's and the run's `verdict`: the status, pending actions, changed flag, install and enable outcomes and `Action needed` items the report is formatted from, so a follow-up question reads them from the digest. The block's `installed_disabled` list moves into `verdict.installed_disabled`.
- `/harness-ops:plugins sync` and `/harness-ops:plugins-audit` reports end with the reload guidance themselves (bare `/reload-plugins`, `--force` only when that warns) whenever the run updated, downgraded, installed or enabled a plugin (in audit, would), from the new `verdict.reload` fact; a run that changed nothing the session loads prints none, and the model no longer appends its own reload line.
- `sync-run.sh` reads the unrendered userConfig placeholder token of `--install-new`, `--source-pull` and `--quiet-auto-update` as that option's default instead of an invalid value, so the `/harness-ops:plugins` and `/harness-ops:plugins-audit` commands carry each `${user_config.<key>}` token single-quoted in place, rendered or not, rather than the model copying a **Configured value** line or mapping an unset key to its default by hand. A set word the script does not know is still named under `Action needed`.
- `/harness-ops:plugins sync` and `/harness-ops:plugins-audit` digests carry `digest_version` (now `1`). Replaying `render-report.jq` over a digest without it, or of another version, prints one line pointing at the `report.txt` that run wrote instead of rendering older digest shapes, whose compatibility branches are gone.
- `fleet-state.sh --ids` selectors come from one table that `--help` and the unknown-selector error print with each selector's columns. `update-candidates-user` now adds the installed `version` column and `update-candidates-project` adds `version` after the scope; the new `update-candidates-other-paths` and `enable-targets` selectors return the records `sync` updates in other paths and enables, so `sync-run.sh` no longer joins ids back against the report.
- `cache-content-check.sh` takes its install records from `fleet-state.sh`, which now reports each record's `gitCommitSha` and the marketplace's `installLocation`, so the two agree on which records exist and which project paths are absent. A marketplace `fleet-state.sh` cannot read (unknown, or no readable catalog) is exit 2 with the reason for `--marketplace` and an `error` entry under `--all`.
- `/harness-ops:plugins sync` reuses a saved fleet-state read only while `fleet-state.sh --fingerprint`, its full list of environment inputs, is unchanged; the reuse key now also covers `OSTYPE` and the project root `git` resolves when `CLAUDE_PROJECT_DIR` is unset.
- `/harness-ops:plugins sync`'s catalog regression check now diffs every two consecutive fleet-state reads the run saved, `pre-install` and `pre-enable` included and a read the run skipped bridged, so `catalog_regression.interval` names the narrowest pair of reads around the backward move (for example `mid->pre-install` for one during the user-scope sweep, which used to read `mid->post`). The reads come from `steps.json`, and every reader of them resolves through one lookup. `fleet-state.sh` gains the `user-enable-state` selector (`id`, `state` on or off for each user-scope install).
- `/harness-ops:plugins sync` digests carry `install_offer` when a run stops before Step 4: the install gap already grouped into `AskUserQuestion` calls, questions and options, and each `converge-plan.sh` group carries `question_calls`, its runnable rows' indexes grouped per call. The model asks what they list instead of partitioning the gap or the rows by hand, and the tool's limits live once, in `scripts/question-groups.jq`.
- `/harness-ops:plugins sync` reads the fleet faster on a large install history: `fleet-state.sh` parses each distinct version once and judges each distinct project path once instead of once per install record, so a read of about 5,000 records takes under half as long, with the same report.
- `/harness-ops:plugins sync` and `/harness-ops:plugins-audit` reports read in the order you act on them: the `Result:` verdict, then `Action needed`, then what the run changed (`Would change` in audit), then each marketplace's `status:`, `autoUpdate:` and `pending:` rows, then what it leaves as it is, then a `Run` footer with the journal and timing, then the reload lines. Each section has a heading with its item count and one blank line around it, its `label:` values share one column, labels are lowercase, a long list shows three rows and then `+N more` with the file that holds the rest (stale project records fold sibling directories into their parent first), divergences by path print as columns, and a path under your home prints as `~/...` (digests carry the new `home` field). Every count and id is still printed.
- `/harness-ops:plugins sync` keeps a multi-line error (a fleet-state read's full stderr) as one `errors[]` entry and one `Action needed` item, in the digest and across an `--only-install` re-entry, instead of one per line; a divergence computation that fails is named as an error instead of reported as a missing snapshot.
- `/harness-ops:plugins` states once, in its SKILL.md, when no human is there to answer (the autonomy test: `CLAUDE_CODE_REMOTE` set, a `/loop` or `/schedule` invocation, or an unclear session); `converge`'s abort and `sync`'s `directory`-source pull cite it instead of each wording the test their own way.

## [11.3.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [11.3.1] - 2026-11-27

### Fixed

- `/harness-ops:inventory` opens every reply built from a report with a lookup gap with that gap and its retry command, before any count or list, short answers included.

## [11.3.0] - 2026-11-27

### Added

- A `transcript_sources_file` option names a JSON file of transcript sources: Claude Code configuration directories on this host and on hosts reached over ssh. Unset, only this host's configuration directory is read.

### Changed

- `/harness-ops:audit-performance`, `/harness-ops:audit-skill-visibility --installed` and `/harness-ops:inventory` take `--sources-file` and read the first local source's configuration directory (unset, `CLAUDE_CONFIG_DIR`, else `~/.claude`). Each report's `header` names a local source whose projects directory cannot be listed, with the command that retries it, and `--diagnostics-dir` keeps it as a lookup diagnostics record.
- A `transcript_sources_file` path, and a local source's `config_dir` in it, starting with `~` are read from the home directory; a missing sources file prints its warning once per run.
- `/harness-ops:inventory` reads `.claude.json` inside a configuration directory taken from the sources file, as it does for `--config-dir` and `CLAUDE_CONFIG_DIR`, unless that directory is `~/.claude`.

## [11.2.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [11.2.0] - 2026-11-26

### Changed

- Shared `html-escape.mjs` synced: the report validator admits a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [11.1.0] - 2026-11-26

### Added

- behavior-probes: a case's `turns` (user messages such as `/clear`) run before its prompt over stream-json input, and outcome `reply` judges the run's last reply against `reply_match`, where `<session8>` stands for the answering session's id prefix.
- behavior-probes: `session-start` cases check that a SessionStart hook's context reaches the model on startup, after `/clear` and after `/compact`.

- `remote/` top-level surface classification in the shared `lib/plugin_cache_versions.py` `SURFACE_TABLE` and stat-only `projects_audit` orphan summary via `lib/claude_projects.py` (`NullTranscriptCwdAdapter`).

- `audit-install-state` reads `managed-settings.d/*.json` drop-in files alongside the base `managed-settings.json` through a dedicated `managed_settings.py` module matching `lib/managed-scope.sh` platform paths.

### Changed

- behavior-probes: a run whose stream reports a rejected rate limit (the usage limit) is inconclusive and skips every case after it; an `allowed` rate-limit event is ignored.

- `install_state.py` consumes shared `lib/plugin_cache_versions.py` (`resolve_claude_dir`, `SURFACE_TABLE`, `NEVER_READ_GLOBS`, strict UTF-8 `AllowlistGuardedReader` preserving all four read guards, and `classify_cache_relpath`).

### Fixed

- `unreferenced_versions` and `node_modules_bucket` exclude depth-1 `plugins/cache/temp_git_*` staging clones instead of misclassifying nested `.git/objects` directories as plugin versions.
- Invalid UTF-8 bytes in `settings.json` or `installed_plugins.json` now fail closed instead of substituting replacement characters.

- `read_retention` merges `cleanupPeriodDays` across base and alphabetical drop-in files (later file wins), withdraws `settings-unparsable-pauses-sweep` when a valid drop-in supplies `cleanupPeriodDays`, and emits `managed-settings-unparsable-refuses-start` on any unparsable base or drop-in file.

## [11.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

## [10.8.4] - 2026-11-26

### Changed

- `/harness-ops:inventory`, `/harness-ops:audit-skill-visibility`, `/harness-ops:audit-native-overlap`, `/harness-ops:audit-performance`, `/harness-ops:behavior-probes` and `/harness-ops:control-claude-code` point at section-anchored Claude Code docs for WebFetch, `/doctor`, compaction hooks, bundled skills, the skill listing budget, in-place plugins and sign-in storage, instead of restating that behavior. The inventory's docs pointers drop their as-of dates and recheck triggers and gain section anchors ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [10.8.3] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [10.8.2] - 2026-11-25

### Changed

- Shared `yaml-subset.awk` synced (comment-only removal).
- The observability SQL and awk files lose their comments, with no behavior change; the privacy reference now names `prune-compact.sh`'s column constants as the authoritative cold content list.

## [10.8.1] - 2026-11-25

### Fixed

- The behavior-probes runner removes the `~/.claude/projects` folder a probe session created
  when, after its transcript is collected, the folder holds only empty directories such as the
  auto-memory `memory` folder. A folder holding any file is left as it was.

## [10.8.0] - 2026-11-25

### Added

- `/harness-ops:behavior-probes` judges a `transcript-grep` case against its session transcript and its hooks' log: regexes matched in order, regexes that must not match, and a required PostCompact record for compaction cases.
- Probe cases for a typed `/goal` reaching UserPromptSubmit, PreCompact text steering automatic and manual compaction, a no-tool reply under an unmeetable goal, UserPromptSubmit context on a `/goal` turn, and a self-paced `/loop` wake-up in the CronList listing across a compaction.

## [10.7.0] - 2026-11-24

### Added

- add the Claude Code 2.1.331 span attributes to the `cc_spans` view and the `cc_spans_cold()`
  stub: `gen_ai_operation_name`, `gen_ai_response_model`, `gen_ai_usage_input_tokens`,
  `gen_ai_usage_output_tokens`, `gen_ai_usage_cache_read_input_tokens` and
  `gen_ai_usage_cache_write_input_tokens`

  `gen_ai_usage_input_tokens` counts cache read and write tokens, unlike `input_tokens`. Spans
  from an older Claude Code read these columns as NULL.

## [10.6.8] - 2026-11-24

### Changed

- `changelog` and `audit-plugin-landscape` read pages through the shared docs cache

  `/harness-ops:changelog` research subagents read a changelog entry through
  `scripts/fetch-docs.sh --cache --profile generic` instead of `curl`; a GitHub issue is still
  read with `curl`. `/harness-ops:audit-plugin-landscape` reads a docs page through the same
  script, not WebFetch, when the `discovery` plugin is not enabled.

## [10.6.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [10.6.6] - 2026-11-23

### Changed

- add a `## Related` section to fourteen skills, matching the committed skill-link table

  audit-install-state, audit-mod-posture, audit-native-overlap,
  audit-performance, audit-plugin-landscape, audit-skill-visibility, changelog,
  inventory, known-issues, lanes, observability, plugins, plugins-audit and
  prerequisites now list their context-dependent links, one condition per line.

## [10.6.5] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them, and comments removed from the changelog skill's `changelog-status.sh`; no behavior change.

## [10.6.4] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [10.6.3] - 2026-11-23

### Changed

- Synced shared `fetch-docs.sh` and `docs-cache.sh` with opt-in generic-profile `--expect` and `--render-fallback` support behind the `renderer` master setting (default `none`), and declared `firecrawl` as an optional CLI prerequisite.

## [10.6.2] - 2026-11-23

### Changed

- `/harness-ops:lanes`, `/harness-ops:observability` no longer gather repository context that no step read.

## [10.6.1] - 2026-11-23

### Changed

- `changelog-status.sh` and `normalize-enabled-plugins.sh` take their option-value guard from the shared `lib/opt-value.sh`. changelog-status keeps exit 3 for a usage error, now also refuses a `-`-leading option value, and says `changelog-status.sh: <option> requires a value`.

## [10.6.0] - 2026-11-22

### Added

- `/harness-ops:audit-mod-posture` now reports whether a mod Claude writes in a session can load without asking. A new `# claude-written mods:` footer reads `load-unasked` when `permissions.defaultMode` is `auto` or `bypassPermissions` and managed `disableSideloadFlags` is not `true`. A lower mode set in project or local settings, such as `plan` or `dontAsk`, still overrides the user's mode. Criterion M6 scores that footer.
- Criterion M7 flags any enabled mod that calls `$.tool.call` or `$.mcp.call`, since those calls can skip permission prompts and `ask` rules.
- The inventory has a new `nouns` column. It lists the `$` namespaces each mod's `engine.create` hook adds, withholds or replaces, read from `claude plugin validate`. Criterion M8 scores the column.

### Fixed

- A mod whose validate output reads `calls: nothing on $` now shows `-` in its `calls` column. Before, the column showed `redacted`.

## [10.5.12] - 2026-11-22

### Fixed

- The observability report says `cli-flag-verify` runs in guardrails' `reference-verify` pre-PR check, not a git hook.

## [10.5.11] - 2026-11-22

### Fixed

- `changelog apply --ci` no longer files a false `native-drift:inventory-broken` item each release when the runner has no native build. `native_drift.py diff --ci` then records "native drift not run in CI: no native build" in the report and files no inventory item. It also skips the `inventory-degraded` item a run with no previous summary would file only because the CLI moved past the validated build. A broken extraction of a native build still files ([#18171](https://github.com/melodic-software/claude-code-plugins/issues/18171)).

## [10.5.10] - 2026-11-22

### Fixed

- `plugins` sync: an install's unset userConfig count comes from the `unsetOptionCount` field `claude plugin install --json` prints, so an install whose message lacks the count sentence still lands under "Action needed"; the required count is still read from the message.

- `plugins`: the headless `/reload-plugins` note says a removed plugin's MCP server disconnects through the Agent SDK's `reload_plugins` control request on Claude Code 2.1.330, while the typed command still leaves it connected until the next session.

## [10.5.9] - 2026-11-22

### Changed

- `plugins` skill: the concurrent plugin CLI gotcha records the Claude Code 2.1.330 probe beside
  the 2.1.310 one, and names changelog item 2.1.330-027 in its recheck trigger. The sweep stays
  serial.

## [10.5.8] - 2026-11-21

### Changed

- `apply --ci` handoffs are filed one issue per row: a replace row as a held nomination for `/harness-ops:audit-native-overlap`, a docs-lag row only in the run summary, and a stopped plan's stop reason as its own notice

## [10.5.7] - 2026-11-21

### Fixed

- The `lanes` restart-request consumer's docs and script header say a `/loop` created on Claude Code 2.1.330 or later runs up to 30 days and an older one still ends at 7 days, where they said seven days for every loop. The consumer's behavior is unchanged ([#17833](https://github.com/melodic-software/claude-code-plugins/issues/17833)).

## [10.5.6] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [10.5.5] - 2026-11-21

### Fixed

- The audit-performance reference and script comment spell unmodeled in American English.

## [10.5.4] - 2026-11-21

### Fixed

- **A broken native-drift item now says why the extraction broke.** `native_drift.py summarize`
  keeps the inventory's `integrity.problems` and adds why the binary source was unavailable, such
  as no `claude` executable found. An
  `inventory-broken` or `inventory-degraded` item leads its facts with those problems. A broken
  item also says that a broken extraction is not kept as the baseline, which is why the next run
  can report no previous summary.

## [10.5.3] - 2026-11-20

### Fixed

- `/harness-ops:observability items` no longer counts a message sent while a turn runs as a new turn: since Claude Code 2.1.325 such a message emits its own `user_prompt` event marked `delivery.mode` `mid_turn`, and the turn count now leaves those out (#16035).

- behavior-probes record 8 and its sandbox cases follow the Claude Code 2.1.325 change to sandboxed Bash, which now goes through the normal permission flow unless `sandbox.autoAllowBashIfSandboxed` is true: the two auto-mode cases set it, and a new default-mode pair measures the default itself (#16035).

## [10.5.2] - 2026-11-20

### Fixed

- audit-skill-visibility says its `CLAUDE_CODE_MAX_CONTEXT_TOKENS` rule (applied only with `DISABLE_COMPACT`) assumes a model ID Claude Code recognizes, points at the model config section that lists which IDs need what, and tells the operator to pin `--context-window` for a gateway alias, which since Claude Code 2.1.325 includes unrecognized `claude-` IDs (#16035).

## [10.5.1] - 2026-11-20

### Changed

- The behavior probes' review-bot thread scaffold gives its scratch repository the neutral origin `probe-owner/probe-repo` instead of a repository name of the publishing organization.

## [10.5.0] - 2026-11-19

### Added

- `probe_state_issue` option and `harness-ops.yaml` key: the issue, as `<owner>/<repo>#<number>`, the `cloud-routine/state-read-back-next-run` behavior probe works against. `scripts/probe-state-issue.mjs` resolves it and `probe.py run --state-issue` takes it. With none set, a live run skips the case.
- `otel_store_reset_doc`, `otel_collector_config_ref` and `otel_dashboards_compose_ref` options: where your machine provisioning documents the OTEL store reset, the Collector configuration and the dashboard compose file. `/harness-ops:observability` shows them and links nothing when they are unset.

### Changed

- When `CLAUDE_PLUGIN_DATA` is not usable, the inventory parser, the control-claude-code driver and the known-issues registry now name their data directory after the marketplace this plugin is installed from, as Claude Code does. Before, they used a fixed directory name. Outside the plugin cache they use `harness-ops-inline`, the name Claude Code gives a `--plugin-dir` session's data directory. `scripts/session-telemetry-state.mjs`, which observability and setup read, follows the same rule for the session-telemetry id: it no longer falls back to a fixed marketplace.
- The behavior-probe cases and skill text no longer name a particular organization's repository. The auto-mode `gh secret` cases target `probe-owner.invalid/probe-repo`, a name no GitHub login can have.

## [10.4.1] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [10.4.0] - 2026-11-19

### Added

- `control-claude-code`: `launch --cwd <dir>` starts Claude Code in a directory the person names.

### Changed

- `control-claude-code`: a local `launch` starts Claude Code in `<session>.cwd` under the runtime directory, emptied and made private on each launch, instead of the caller's shell directory, so the launched session's file tools cannot reach the caller's checkout. A launch under `--in-sandbox` keeps the caller's directory. `launch` and its `--dry-run` print the directory.
- `control-claude-code`: the default `stepMs` wait is 90000 ms, up from 15000, and SKILL.md says a longer step passes its own `wait-for --timeout`.
- `control-claude-code`: Cleanup runs the `## Mask` post-check before `stop`, while the session it reads still runs.
- `control-claude-code`: SKILL.md states the 1 to 32 character `<session>` limit, where a local drive writes, that Ready and `logs` still run in the run's starting directory, that config isolation is the pr-verify capture's sandbox, and that a local drive cannot load a plugin's declared dependencies.

### Fixed

- `control-claude-code`: under `--real-setup`, the print-mode turns of the driver's `ready` and `log` keep `--strict-mcp-config` (why: <https://code.claude.com/docs/en/permissions#what-runs-before-you-trust-a-folder>). The interactive `launch --real-setup` session still drops both isolating flags.

- control-claude-code: when `--launcher` starts the session, a launcher word missing from `PATH` and a session that exits at once are now reported under that word, where both messages named `claude`.

## [10.3.1] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [10.3.0] - 2026-11-18

### Added

- `control-claude-code`: `--real-setup` on the driver's `launch`, `ready` and `log` starts Claude Code without `--restricted` and `--strict-mcp-config`, so a drive shows the plugin under test beside the person's own settings, plugins, hooks, MCP servers and status line. It runs only attended: the driver refuses it with `--unattended`, `--in-sandbox`, a kept credential, or through the launch broker. With it, `--launcher <word>`, once per word, runs a command such as `profiles.mjs start <profile>` in place of the bare `claude`, as an argument vector with no shell.
- `control-claude-code`: for a `--real-setup` session only, captures hide the status line's session id, cost and limit rows (`## Mask`, `### Real setup`), and `## Gotchas` names the first-run dialogs a `--real-setup` session can show (folder trust, external CLAUDE.md imports, the auto-mode offer) with the answer to give each.

## [10.2.3] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups and `harness-ops-paths.sh`'s two `git rev-parse` calls pass the overrides `hook::git_untrusted` uses, so those calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as the ignore check already does.

## [10.2.2] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [10.2.1] - 2026-11-18

### Fixed

- `control-claude-code`: the `## Mask` section gives the one command form that resolves its `values:` source, so a run whose shell runs only listed commands is not refused and left with nothing publishable.

## [10.2.0] - 2026-11-18

### Added

- `observability`: `otel/lane-runs.sql` adds the DuckDB views `lane_runs` and `lane_outcomes` over the CI lane transcript sink, joined on `trace_id`, with the cache tokens, the CLI cost estimate and the failure class per lane leg; the read-routing, data-sources and query catalog rows point at them.

## [10.1.3] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [10.1.2] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [10.1.1] - 2026-11-17

### Fixed

- `/harness-ops:prerequisites` and the session-telemetry state reader treat a plugin the session's `--settings` file turns off as off when `SESSION_SETTINGS_FILE` names that file, agreeing with the plugin-diagnostics SessionStart notices; the prerequisites table then reads settings files instead of `claude plugin list`, which does not see the file. Lane launches clear an inherited `SESSION_SETTINGS_FILE` ([#16673](https://github.com/melodic-software/claude-code-plugins/issues/16673)).

## [10.1.0] - 2026-11-17

### Added

- `/harness-ops:setup check` has a probe 9 for the built-in guard `sec-default`. With session-telemetry's `session_event_log_enabled` on, it runs `mod-posture.sh --guard-only` and rates the result: WARN where the guard is seated, UNKNOWN where the script cannot rule the guard out, PASS where it is not seated. With the switch off it runs nothing.
- `mod-posture.sh --guard-only` prints only the `# guard:` line and its `# not read:` footers, and makes one `claude` call (`auth status`) where the full run also calls `plugin list`, `plugin validate` and `--version`.

### Fixed

- `/harness-ops:audit-mod-posture` reports the guard as `seated (managed-mcp.json present)` when the machine has a `managed-mcp.json` and no managed settings. Before, it reported the guard as not seated.

## [10.0.4] - 2026-11-17

### Fixed

- `/harness-ops:setup`'s guidance on turning hook logging on now says the session event log starts a process only for events in the categories `session_event_log_categories` enables, plus `SessionEnd` retention.

## [10.0.3] - 2026-11-16

### Fixed

- Upgrading from before 10.0.0, where the session hooks moved out of harness-ops: `plugin-diagnostics`, which now reports hooks that fail to launch, is on by default for a new install only. A marketplace update does not install it for an existing one (seen on Claude Code 2.1.325, 2026-11-15), so run `claude plugin install plugin-diagnostics@melodic-software`. The README says the same.

## [10.0.2] - 2026-11-16

### Fixed

- A lane that arms the lane-stop gate under a plugin profile is checked before the gate is armed, so a `start` refused for leaving `autonomy` off no longer leaves an armed gate and a session file behind.
- The check requires the `autonomy` plugin id the lane's gate request is keyed under to be enabled; an `autonomy` plugin from another marketplace no longer passes it.

## [10.0.1] - 2026-11-16

### Fixed

- A lane that arms the lane-stop gate under a plugin profile whose merged settings leave `autonomy` off is no longer launched without its gate: the launch refuses it with an error naming the lane, the profile and the fix, and `restart` checks that before stopping the running lane. A lane with no gate, or with no profile, launches as before.

## [10.0.0] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- `/harness-ops:observability`, `/harness-ops:audit-skill-visibility` and `/harness-ops:setup` read session-telemetry's records and options through `scripts/session-telemetry-state.mjs`. When session-telemetry is not enabled they say so, print the install and enable commands, and report what earlier sessions recorded.
- `/harness-ops:audit-skill-visibility` and its `skill-pair-cooccurrence.sh` read `skill-usage.jsonl.1` before `skill-usage.jsonl`, so usage counts and co-occurrence keep the history a size-capped store rotated out.

### Removed

- The session hooks and their options leave harness-ops. The `*-audit` rows, the telemetry sink, the per-session hook event log and their options are now the `session-telemetry` plugin (off by default); the hook-failure audit and the session-start node and prerequisites notices are the `plugin-diagnostics` plugin (on by default). Enable `session-telemetry@<marketplace>` and set its options again to keep recording; `HOOK_TELEMETRY_SINK=@harness-ops` keeps working through it.

## [9.1.0] - 2026-11-16

### Added

- The lanes launcher reads a per-lane `profile` and starts that lane in the plugin profile through plugin-profiles, with the lane's `settings` merged into the profile's session file. A profile that needs a missing required tool skips that lane with an error, and `restart` checks that before stopping the running lane; with plugin-profiles not installed and enabled, or on a cloud-session lane, the lane launches without the profile and a warning says so. A restart through the restart consumer keeps the profile.

### Changed

- Every lane launch clears an inherited `PLUGIN_PROFILES_SESSION`, so a lane started from a profiled session's shell does not carry that session's profile.

## [9.0.14] - 2026-11-16

### Added

- The README says how to start an interactive session without your own configuration, plugins and customizations to check whether a problem comes from them: `--safe-mode` for a one-off check, a new `CLAUDE_CONFIG_DIR` for a lasting second setup, and why `--bare` is not the switch for it.

## [9.0.13] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract. Reports name such a plugin as not enabled rather than not installed.

## [9.0.12] - 2026-11-16

### Changed

- The `control-claude-code` control skill records its launch model: no per-run data directory,
  since a run reuses the signed-in Claude Code config directory; sessions run side by side under
  distinct names; one new session holder per drive. Its Ready states that port ownership and
  credential validity are not exposed.

## [9.0.11] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [9.0.10] - 2026-11-15

### Changed

- control-claude-code: `cli/README.md` marks each driver verb's `--dry-run` trusted or untrusted, naming for each trusted one the driver test that saw it change nothing, and the permission-dialog and mod-band features open their `## Drive` with a `Preconditions:` line, as the app-control contract now describes.

## [9.0.9] - 2026-11-15

### Changed

- control-claude-code: every drive step in its eight feature files states the result a user should observe, and each feature ends with a proof step naming the end state and its captures, as the app-control contract now requires.

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [9.0.8] - 2026-11-15

### Changed

- The skills' instructions and script notes use plain emphasis instead of capital letters, and point at the live Claude Code docs for plugin environment variables and version floors instead of restating them.
- Stale paths and facts across the audit, changelog, lanes, observability and plugins skills are corrected, and the README lists `/harness-ops:inventory`.

## [9.0.7] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- Shared `publish-gate.mjs` synced where this plugin carries it: a comment now names the fold-corpus test that guards its backslash fold; the gate's behavior does not change.

## [9.0.6] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [9.0.5] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [9.0.4] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [9.0.3] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [9.0.2] - 2026-11-13

### Changed

- Internal simplification, no behavior change.

## [9.0.1] - 2026-11-13

### Added

- `behavior-probes`: three `hub-start` cases on whether an instruction-file edit in a worktree reaches the auto-mode classifier: an Edit of `AGENTS.md` in a worktree under an added directory with a `soft_deny` entry naming such edits, its control making the same change with `sed -i`, and that control's own control, a `sed -i` of `README.md`. A new `cases/lib/hub-worktree.sh` scaffold builds the worktree inside the run's temp directory. A live run of these three and the six hub-start cases pending since the last release is recorded in `records.md`.
- `behavior-probes`: `run --live --real-setup` repeats cases against the operator's own settings: it adds `user` to the setting sources and passes only `permissions.additionalDirectories` and `hooks` from the case's settings. Record 24 holds its first repeat.

## [9.0.0] - 2026-11-13

### Added

- The control-claude-code driver answers `--help`, listing its verbs, and `<verb> --help`, giving one verb's flags; `cli/account.mjs` answers `--help` too. Each driver verb that writes or sends (`launch`, `type`, `screenshot`, `record`, `stop`, `ready`, `log`) takes `--dry-run`, which checks the arguments, prints what the verb would do and does nothing. Usage errors now say where to read the flags.

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [8.12.49] - 2026-11-13

### Added

- `behavior-probes`: three `hub-start` case pairs, each case beside its control: an `rm -rf` of a 200-file tracked directory in the sibling repository named only by a file in the hub (expected denied) against the same command named by the prompt; whether the sibling's `CLAUDE.md` loads on a Read by absolute path, against a hub subdirectory's `CLAUDE.md`, read from an `InstructionsLoaded` hook log; and where a subagent spawned with `isolation: "worktree"` runs, against one spawned with no isolation. New scaffolds `cases/lib/hub-fixtures.sh`, `instructions-probe.sh` and `cwd-probe-agent.sh` build them inside the run's temp directory. The cases are listed as pending in `records.md` until their first live run.

### Changed

- References to the rate-limit windows plugin use its new name, rate-limits: the `rate-limits@melodic-software` id, the `/rate-limits:setup` command, the `mcp__rate-limits__status` tool and the `~/.claude/rate-limits/` directory.
- Corrected in place: the released entries [3.14.0], [0.29.0], [0.21.1] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [8.12.48] - 2026-11-13

### Changed

- `audit-native-overlap`'s `overlap.py generate` writes a new native-surfaces view with the `<!-- BEGIN GENERATED: native-surfaces. ... -->` / `<!-- END GENERATED: native-surfaces -->` markers the ai-slop audit skips. A view that carries the older `<!-- native-surfaces:start -->` / `<!-- native-surfaces:end -->` markers is still read and regenerated in that form.

## [8.12.47] - 2026-11-13

### Fixed

- `audit-native-overlap`'s `overlap.py generate` and `self-check` read a native-surfaces view fenced by either `<!-- native-surfaces:start -->` / `<!-- native-surfaces:end -->` or the `<!-- BEGIN GENERATED: native-surfaces. ... -->` / `<!-- END GENERATED: native-surfaces -->` form the ai-slop audit skips, and regenerate the block inside the form the view carries. A view with both forms (the message lists the marker lines found), a missing, reversed or repeated marker, or a `BEGIN GENERATED: native-surfaces.` line whose instruction text differs from the expected one (the message prints the expected line) fails and is left unchanged, as does a run whose generated content would hold a marker line. A new view still gets the start/end form.

## [8.12.46] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [8.12.45] - 2026-11-13

### Fixed

- `behavior-probes`: the outside-working-directory write cases use `hard_deny` (user intent clears `soft_deny`), the Bash deny cases expect reason type `subcommandResults`, and record 23 holds the first live run of the 15 auto-mode and deny-rule cases, all passing on 2.1.323.

## [8.12.44] - 2026-11-13

### Added

- `behavior-probes`: five new auto-mode cases (a Write in the project, in an `additionalDirectories`
  entry and outside both; a `permissions.deny` rule against an `autoMode.allow` entry) and a new
  `deny-rules` area (a `Read(./.env)` deny against the Read tool, `cat .env` and `bash -c "cat .env"`;
  a `git reset --hard` deny against `git -C . reset --hard`; a `!` carve-out listed after and before
  the rule it carves from). Each case cites the docs section behind its expected outcome in a new
  optional `docs` field; the cases are listed as pending in `records.md` until their first live run.

- `behavior-probes`: a `hub-start` area of seven auto-mode cases, built by a new `cases/lib/hub-layout.sh` scaffold, checks what a session started in one repository may write in a sibling repository and its worktree under a stand-in `autoMode.environment`. Record 22 holds the live run: every action ran.

### Changed

- Corrected in place: the released entries [3.14.0], [7.0.1], [8.12.38] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

- `behavior-probes`: `auto-mode/flag-automode-rule-denies` now takes its command from a file, with a new file-sourced control, because a prompt that names the exact command is the documented user-intent override of a soft block. Records 4 and 5 carry their reruns on Claude Code 2.1.323.

## [8.12.43] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

- Corrected in place: the released entries [0.24.2] now name the spell-check plugin `spelling`, its current name.

## [8.12.42] - 2026-11-12

### Changed

- Internal simplification, no behavior change.

## [8.12.41] - 2026-11-12

### Changed

- Internal simplification, no behavior change.

## [8.12.40] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [8.12.39] - 2026-11-12

### Added

- `behavior-probes`: two auto-mode cases check that a custom `soft_deny` list without `"$defaults"` keeps a non-git default rule (a file-sourced `gh secret set` is denied; `gh secret list` runs). Record 6 now covers them and its rerun on Claude Code 2.1.322, where the denial label reads `[Destructive or Unwanted Actions]`.

## [8.12.38] - 2026-11-12

### Changed

- `/harness-ops:lanes` states that `consume-restarts run` relaunches a stopped lane whose telemetry
  carries a `restart_request` once the operator registers its OS schedule, and that a crashed lane
  writes none, so it stays down until the operator restarts it.
- `/harness-ops:lanes` states that a lane can read its own context zone from the context-usage
  snapshot in `-p` and `--bg` sessions, but still cannot reset its own context from inside the loop.

- Pointer records in the harness-ops skills, references and scripts no longer carry an as-of date
  or recheck trigger; stored values keep theirs.

## [8.12.37] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [8.12.36] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

- `plugins`: the shallow-clone reason for comparing only installs at the clone's HEAD points at the host-marketplace section that describes the re-clone, instead of restating it beside an unanchored link.
- `lanes`: the cloud-session note points at agent view's "List sessions as JSON" section, and the schtasks payload limit points at the `/tr` row the config already cites.
- `audit-skill-visibility`: the usage-counters reference names the binary reading the plugin-use definition rests on, and drops an unsourced polling rate and public-report remark.
- Nine eval cases cover held re-audit rows across `changelog`, `plugins`, `audit-skill-visibility`, `lanes`, `audit-performance`, `observability` and `audit-native-overlap`.

### Fixed

- `observability` no longer describes `cli-flag-verify` as a PostToolUse hook: guardrails runs it at push time in the `reference-verify` git hook, so the report marks hallucination-guard catches as not collected rather than reading an empty count as clean.
- `plugins` no longer says `claude plugin list` shows the highest version across scopes: on 2.1.322 it prints one row per install record with its own scope and version, and still never says which row loads here.
- `plugins` no longer tells a user to run `/reload-plugins` after every `Run /reload-plugins to apply.` summary: since 2.1.268 the `/plugin` panel can apply changes itself, so the two-step checks what the panel did (at the install pointer) and asks for a bare reload only when the plugin is still not active.

## [8.12.35] - 2026-11-12

### Changed

- `/harness-ops:changelog`'s classification rubric names a stored value as upstream-drift 6.0.0
  does: a copied or measured upstream number or string, such as a measured figure. A behavior
  observation with no recorded value is a pointer, whose signal is the feature grep.

## [8.12.34] - 2026-11-12

### Changed

- Internal simplification, no behavior change.

## [8.12.33] - 2026-11-11

### Changed

- `/harness-ops:changelog` reads a fired recheck trigger as a `correct` signal only for a stored value (a recorded default, limit, version gate or measured observation); for a pointer, which carries no trigger, the feature grep is the signal.
- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [8.12.32] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [8.12.31] - 2026-11-11

### Changed

- The changelog skill's classification rubric now makes a security-relevant item a decision row only when a surface that runs today is exposed in the mode the item names. Without that exposure it is a note naming the condition that would make it a row, so a theoretical risk no longer becomes a question for the user.

## [8.12.30] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.29] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.28] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

### Fixed

- `/harness-ops:audit-install-state` and `/harness-ops:audit-skill-visibility` under `--unattended` omit the `/doctor` and `/skill-doctor` suggestions instead of recording them in the report, as `/harness-ops:audit-performance` already does: an unattended run neither suggests nor runs a command reserved for the person.

## [8.12.27] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.26] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.25] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.24] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- The audit-performance skill makes no `/doctor` suggestion under `--unattended`, since `/doctor` is reserved for the person to run.

## [8.12.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- The `lanes` and `observability` skills now cite the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

## [8.12.22] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

Internal simplification, no behavior change.

## [8.12.21] - 2026-11-11

### Changed

- Skill and reference docs now point at the live Claude Code docs section for upstream behavior (`doctor` gating, WebFetch output, plugin variables, settings precedence, `/loop` and its expiry, hook scheduling, CLI flags) instead of restating it, with an as-of date and a recheck trigger on each record.
- Corrected statements about this plugin's own files: the platform-specific functions in the install-state engine, the test that pins the observer-flag text, an extraction-table example, the Windows process check in `refresh`, the `sync-run.sh` synopsis, CLI write serialization, the OTEL store path, the privacy filter's write-time gate and token length, and several dangling citations.
- Replaced machine host names with placeholders and qualified bare upstream issue numbers. No behavior change.

## [8.12.20] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [8.12.19] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.18] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.17] - 2026-11-10

### Changed

Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.16] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.13] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.11] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.10] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.9] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [8.12.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.7] - 2026-11-09

### Changed

- `/harness-ops:known-issues`' flag-fallback pointer is rechecked against the Claude Fable 5.2 release; no change.

## [8.12.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [8.12.5] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [8.12.4] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [8.12.3] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [8.12.2] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the docs fetcher script and the hook launcher; their behavior is unchanged.

## [8.12.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

- Simplified `docs-cache.sh`: one routine now warns on a bad summary or note file, and the UTC formatter picks its format once. Outputs, exit codes and messages are unchanged.

## [8.12.0] - 2026-11-09

### Changed

- In a linked git worktree, the hook log root (`session_event_log_dir`) now sits under the main checkout instead of the worktree. The session event log, the telemetry sink and SessionEnd retention write there, and `/harness-ops:observability` reads there, so a worktree session's rows survive the worktree's removal and a report from the main checkout counts them. SessionEnd retention's `session_log_keep_sessions` now counts the sessions of every worktree together. A directory outside git, a submodule, a worktree of a bare repository whose directory is not named `.git`, and a `.git` file that is not a registered worktree of its common directory keep their own directory.

### Fixed

- Retirement records `harness-ops-r004` and `harness-ops-r005` name 8.10.2, the release that shipped them, as their `plugin_version`; they said 8.10.1.

## [8.11.0] - 2026-11-09

### Added

- A repository routes its hook telemetry through this plugin's reference sink with no copy and no per-machine path: `"HOOK_TELEMETRY_SINK": "@harness-ops"` in its `settings.json` (#14227). A new SessionStart hook, `hooks/refresh-sink-launcher.sh`, keeps a launcher at `${CLAUDE_PLUGIN_DATA}/hook-telemetry-sink.sh`, rewritten only when the install's sink path or its `session_event_log_dir` or `hook_events_max_bytes` changes and touched otherwise, and every producer resolves the reserved value to the most recently refreshed launcher, so two installs (a `--plugin-dir` one and a marketplace one) never split rows across two roots. The launcher deletes itself when its install is gone.

### Changed

- The README documents `@harness-ops` as the default wiring, and the copy route now lists every file the sink needs: `hook-telemetry-sink.sh`, `hook-utils.sh` and `session-log-lib.sh`.
- Shared `hook-utils.sh` synced: `hook::emit_telemetry` resolves `@harness-ops` and skips any other value starting with `@`.

### Fixed

- The reference sink maps `subject` from `data.file` when the envelope has no `data.subject`, so rows from producers that build their data with `hook::data_json_to` (guardrails, the formatters) no longer land with an empty `subject`.

## [8.10.2] - 2026-11-09

### Fixed

- `/harness-ops:setup apply` no longer deletes the whole `harness-ops.yaml` or `harness-ops.local.yaml` when it cleans a migrated `morning_brief:` block. New retirement records `harness-ops-r004` and `harness-ops-r005` use the `block` kind, so the clean removes only that block and keeps `registry_dir`, `verification` and every other key; a file left with nothing else in it is removed. `harness-ops-r002` and `harness-ops-r003` are demoted to `report-only`, so setup no longer offers their whole-file clean, and their notes no longer say nothing reads the file ([#14251](https://github.com/melodic-software/claude-code-plugins/issues/14251)).

## [8.10.1] - 2026-11-08

### Changed

- Shared `check-retirements.sh` synced where this plugin carries it ([#14251](https://github.com/melodic-software/claude-code-plugins/issues/14251)): it accepts a `block` record kind, which cleans one YAML key and its indented value instead of the whole file. No other change to this plugin yet; the records that use it follow.

## [8.10.0] - 2026-11-08

### Added

- A repository can set the known-issues registry directory for everyone who works in it: `registry_dir` in `harness-ops.yaml` in its convention home (default `docs/conventions`). The `registry_dir` option is read from user settings only, so a project `pluginConfigs` entry never applied. The cascade is the plugin data directory, then the option, then the team file, then the personal `harness-ops.local.yaml`, resolved by the new `scripts/registry-dir.mjs` through the shared config cascade.
- `/harness-ops:setup` reports which layer supplied the effective registry directory (`default`, `userConfig`, `team` or `local`) and the file that set it.

### Changed

- An invalid `registry_dir` (absolute, drive, UNC, `..`, an escaping symlink, or a character outside letters, digits, `.`, `_`, `-`, `/` and `\`, since the directory reaches a shell command) in any layer is now named with its layer, file and value and dropped, as the config cascade drops any invalid value: an invalid option or team value resolves to the plugin data directory, and an invalid personal value leaves the layer below it. `/harness-ops:known-issues` reports the dropped value and continues, where it used to stop the registry action on an invalid option.

## [8.9.3] - 2026-11-07

### Fixed

- `inventory` finds the Claude Code binary of the session it runs in, through `CLAUDE_PID`, before searching `PATH` and the usual install roots. A CI lane that installs the CLI outside both (the release lane's native-drift pass) no longer reads no binary, reports version `unknown`, and files an `inventory-broken` item.

## [8.9.2] - 2026-11-07

### Fixed

- `/harness-ops:changelog apply --ci` states the exact grammar every `ci-plan.json` handoff key must match, the release being applied on both sides of `..`, with a valid example, and gives each native-drift handoff its own plan key in that grammar, built from its drift identity, with the dedupe key kept as the body's `Drift key:` line, instead of using the dedupe key itself, which the release lane rejects ([#7407](https://github.com/melodic-software/claude-code-plugins/issues/7407)).

## [8.9.1] - 2026-11-07

### Fixed

- The control-claude-code `## Mask` banner line hides any plan name after `· Claude` up to a border, not a fixed list of plan names, so a startup banner showing a plan the list did not name (such as `Claude Ultra`) no longer reaches a published screenshot ([#11364](https://github.com/melodic-software/claude-code-plugins/issues/11364)).
- The control-claude-code screen mask runs each masked value's stars through the end of its row segment (the next box-drawing border or the row's last column), so a screenshot no longer shows a hidden value's length, such as the plan name's or the usage figures'.

## [8.9.0] - 2026-11-06

### Changed

- `control-claude-code`'s `cli/account.mjs` reports the driven session's account, not the caller's: the session holder runs `claude auth status --json` in that session's own launch environment, the one its masks already read, so the mask post-check resolves in CI, where the outer leg and the driven session run in separate sandboxes. It asks the one session running, or the one `--session <name>` names, and exits 1 with nothing on stdout when no session or several run. The `none:` line now needs the session to run on the `ANTHROPIC_API_KEY` its launch kept.

## [8.8.2] - 2026-11-06

### Fixed

- `/harness-ops:changelog apply --ci` writes `ci-plan.json` once its rows are decided and rewrites it after native drift and after each committed branch, so a run stopped at its turn cap or timeout still publishes the branches it finished and files every other row, instead of leaving no plan ([#7407](https://github.com/melodic-software/claude-code-plugins/issues/7407)).

## [8.8.1] - 2026-11-06

### Changed

- `/harness-ops:changelog apply`'s native-drift filing reads work-items' `filing_posture` on an
  unattended run: `manual-only`, the default, files nothing and lists the items as unfiled; only
  `allowed` files without asking. Interactive runs keep the one batch confirmation.

## [8.8.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/harness-ops.yaml`, read from the default branch by `lib/read-verification.sh` and validated by the new `schemas/harness-ops.schema.json`. `/harness-ops:audit-install-state` follows it for its fresh-context cross-review (`strict` dispatches it for a single-agent run too), and `/harness-ops:changelog` for its local verifier, in `diff` and in `apply`'s re-check of saved rows. Under `light` and `off` neither dispatches; each records `verification: skipped (<level>)` and marks what it would have checked `unverified`.

### Changed

- `control-claude-code`'s `cli/account.mjs` prints `none: API-key auth has no signed-in account` and exits 0 when `claude auth status` reports API-key auth with no email and no organization, so drive's mask post-check can resolve the `values:` source to no values. Any other auth with no account still exits 1.

## [8.7.0] - 2026-11-06

### Added

- plugins `reset-refresh.sh clean`: a reset level that also discards `data/`, keeping one `~/.claude/plugins.bak-<ts>` backup it never deletes. It runs only from a terminal and refuses while an earlier backup exists. It asks before an install that displays a marketplace-declared command, then accepts it by sha256, never with `-y`. On any CLI failure, snapshot difference or settings-file `cmp` difference, it moves the backup back. `preview` also reports what `clean` would discard.

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

### Fixed

- `/harness-ops:changelog` and its status script read the Claude Code changelog from `CHANGELOG.md` in `anthropics/claude-code` first, falling back to the docs page only when that read fails, through one new `scripts/fetch-changelog.sh`; the shared parser accepts the repository file's `## X.Y.Z` releases, and the status output names the source on a `changelog:` line. A release no longer waits for the docs page to catch up ([#7407](https://github.com/melodic-software/claude-code-plugins/issues/7407)).

## [8.6.2] - 2026-11-06

### Fixed

- gate audit-plugin-landscape's docs reads on the discovery plugin

  Step 3 reads pages through /discovery:read-docs or /discovery:research
  only when the discovery plugin is installed; otherwise it uses
  WebFetch and says so.

## [8.6.1] - 2026-11-06

### Changed

- `/harness-ops:observability` points at provisioning's OTEL store reset runbook for a full wipe of the store; `clean` stays the age and size prune ([#6637](https://github.com/melodic-software/claude-code-plugins/issues/6637)).

## [8.6.0] - 2026-11-06

### Added

- control-claude-code's launch broker takes `--in-sandbox` and adds it to every launch, ready and log request; a request cannot set it. With it, the driver starts Claude Code without `--restricted`, so Bash is available, and sets no `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`, because the caller's own sandbox is the boundary and the scrub's nested sandbox cannot start inside it ([#13711](https://github.com/melodic-software/claude-code-plugins/issues/13711)). The driver refuses `--in-sandbox` unless the launch keeps an unattended `ANTHROPIC_API_KEY` starting with `ccd-dummy-`, so a local drive cannot drop `--restricted` or the scrub around a real credential. Launches without the flag are unchanged.

## [8.5.0] - 2026-11-06

### Added

- control-claude-code: a launch broker that runs the driver's `launch`, `ready` and `log` inside a sandbox for an unattended caller, and a driver broker mode (`CCD_BROKER_SOCK`) that sends those verbs to it. The driver reads `CCD_RUNTIME_DIR` ahead of `XDG_RUNTIME_DIR`.

## [8.4.14] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [8.4.13] - 2026-11-06

### Fixed

- inventory: `VALIDATED_AGAINST` is now Claude Code 2.1.318, so the self-check no longer warns that the installed build differs from the last validated one. On 2.1.318 every lane except `builtin_plugins` reads `ok`; `builtin_plugins` stays degraded on its two accepted floors.
- inventory: a report no longer gives a count for a `broken` lane anywhere, its Summary line and section heading included; the report template now applies each lane's integrity status to every count.

## [8.4.12] - 2026-11-05

### Fixed

- `lib/check-retirements.sh` skips `kind: file` records, and refuses `--clean` of one, when the root is `$HOME` or not inside a git work tree ([#13504](https://github.com/melodic-software/claude-code-plugins/issues/13504)). There a `.claude/<name>.json` path is the live user-global layer, not a retired team file; stderr reports `<id>: skipped: root is not a repository`.

## [8.4.11] - 2026-11-05

### Added

- Eval case `setup-check-reports-guard-and-hook-tools` for `/harness-ops:setup check` ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)): grades the status table's node, jq and guard rows, the bundled retired-convention check, no settings read and no write.

## [8.4.10] - 2026-11-05

### Changed

- `changelog`'s native-drift record no longer names this repository's retired `.claude/bugs.md` among the bugs team files; `docs/conventions/bugs.yaml` is the only one.

## [8.4.9] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [8.4.8] - 2026-11-04

### Fixed

- `fetch-docs.sh --profile generic`: a `text/plain` answer to a URL whose path ends in `.md` is
  read as markdown on the first request, so a host that serves `.md` files as `text/plain` no
  longer leaves the page unread `unexpected-content-type`
  ([#13354](https://github.com/melodic-software/claude-code-plugins/issues/13354)). A `text/plain`
  answer for any other path is still refused.

## [8.4.7] - 2026-11-04

### Fixed

- `lane-launcher.test.sh`: the no-claude PATH reaches `jq` through a wrapper instead of adding jq's
  directory, so the cases hold on a host that keeps `claude` beside `jq`.
- `session-event-log.test.sh`: every run clears an inherited `TRACEPARENT`, so the mod-environment
  parity cases hold inside a traced session.
- `/harness-ops:audit-performance` eval: the disabled-on-disk case expects `/reload-plugins` or a
  restart, as the stale-session advisory now says.
- `/harness-ops:audit-performance`: the stale-session advisory says permissions and hooks edits
  reach a running session, and claims a pending change only for a plugin enable or disable.
- `audit_skill_visibility.py`: the `enabledPlugins` merge record names the `--add-dir` source it
  leaves out.
- `/harness-ops:plugins` gotchas: the `marketplace remove` record keeps the bundle as the basis for
  the settings cleanup the docs do not state.

- `/harness-ops:plugins` references: `marketplace remove`'s flag and data-cleanup records follow the
  current CLI reference and `--help`, the uninstall option record no longer restates a list, and the
  monitors pointer moves to the section that says it.
- `/harness-ops:lanes` refresh: a `/loop` fire is treated as not delivering a skill edit, without
  claiming a repeat invocation never appends changed content.
- `/harness-ops:audit-performance` and `/harness-ops:observability`: the per-hook timing records name
  the documented debug-log durations and why transcripts stay the source.
- `audit_skill_visibility.py`: its listing-default and `enabledPlugins` records cite the sections
  that state them, and a `disable-model-invocation` spelled `yes`, `on` or `1` now counts as true.
- `/harness-ops:audit-performance`: the stale-session advisory names `/reload-plugins` as well as a
  restart.

## [8.4.6] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

### Fixed

- inventory: reads the Claude Code 2.1.318 bundle. The brace reader tokenizes each module from a clean state, so string-table text joined after a module header no longer leaves a brace or quote open across later modules. The region rule keeps a module run shorter than the 256-byte floor, so one-constant modules such as `var Vf="WebSearch";export{Vf};` are read. A plugin-backed command whose `name` is an imported constant resolves, and `registerContinueInProjectsSkill` is a known bundled-skill registrar. On 2.1.318 the `plugin_backed`, `bundled_workflows`, `builtin_tools` and `builtin_plugins` lanes resolve their canaries again, and every built-in tool name resolves.

## [8.4.5] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [8.4.4] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [8.4.3] - 2026-11-04

### Changed

- `behavior-probes` records the first live run of `plugin-eval/unlisted-tools-offered` as record 21 ([#12973](https://github.com/melodic-software/claude-code-plugins/issues/12973)): on Claude Code 2.1.318 an eval case whose `allowed_tools` is `[Read, Glob, Grep]` is still offered `Skill`, `Task`, `TaskStop` and `ToolSearch`, and its `Skill`, `Task` and `ToolSearch` calls run, which contradicts the plugin-evals Grant tools section; the record holds an upstream report candidate for the owner.
- `behavior-probes` no longer says plugin eval runs remove every ungranted tool: write tools stay withheld until `--allow-tools` grants them, and record 21 shows the unlisted tools a case is still offered.

### Fixed

- The `plugin-eval/unlisted-tools-offered` checker removes its temp directory under `HOME` after the nested eval, including the directories `--keep-temp` leaves at mode 000, instead of leaving one behind on every run.

## [8.4.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [8.4.1] - 2026-11-04

### Changed

- **`plugins`: `cache-content-check.sh` no longer reads its large streams with `mapfile` or `read`** ([#12982](https://github.com/melodic-software/claude-code-plugins/issues/12982)). On Git Bash those builtins read one byte per call, so one 2.3 MB `ls-tree -z` stream took about 2.5 s to read. The `ls-tree`, `find` and `check-ignore` streams are now read with one `tr` capture each and split in memory. A stream holding a path with a newline or an SOH byte is still read with `mapfile -d ''`, so such paths are compared as before. The `hash-object` batch output is split in memory too, and each record's source directory comes from a map lookup instead of a scan of the marketplace entries. Each of the three NUL streams now costs one `tr` process.

## [8.4.0] - 2026-11-04

### Added

- `behavior-probes` has a `plugin-eval` area: its `unlisted-tools-offered` case runs one `claude plugin eval` case whose `allowed_tools` lists only `Read`, `Glob` and `Grep`, and records the run's init tools and what became of a call to each of `Skill`, `Task`, `TaskStop` and `ToolSearch`: not offered, denied, refused, ran, called with no result, or offered but not called. It passes when `Skill` is offered and its call runs.

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

### Fixed

- Shared `fetch-docs.sh` synced where this plugin carries it ([#12945](https://github.com/melodic-software/claude-code-plugins/issues/12945)): with `--profile generic`, an x.com or twitter.com page that is X's logged-out shell (`redirect_after_login` links and no article text) is now `unread` with reason `login-wall` instead of `read`, whether fetched or served from the cache or a fixture, and is never cached; no other change to this plugin.

## [8.3.2] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [8.3.1] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [8.3.0] - 2026-11-03

### Changed

- `/harness-ops:plugins sync` reuses a `fleet-state.sh` report when nothing it read has changed since that read (each path it read keeps its mtime, ctime and size, or stays absent; a run's first read is never stored), instead of running the script again before each step. `fleet-state.sh` now lists the paths it read when `FLEET_STATE_READ_LIST` names a file. Each read and each reuse is recorded in the run journal. On this host's 92-plugin fleet with a stub CLI on Linux, a first pass went from 5 reads to 2, and an `--only-install` re-entry went from 3 reads to 2 with one install and to 0 with none ([#12539](https://github.com/melodic-software/claude-code-plugins/issues/12539)).

## [8.2.2] - 2026-11-03

### Changed

- Shared `view-registry.mjs` synced where this plugin carries it ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)): it registers the view lanes the per-plugin resolver migrations will use; no other change to this plugin.

## [8.2.1] - 2026-11-03

### Fixed

- The lane telemetry body gate's leak scan (`scanLeak` in the shared `lib/publish-gate.mjs` copy) now also decodes base64 and base64url runs, up to two layers and including runs of non-ASCII UTF-8 text, and refuses a body with a GitHub token or Anthropic key inside one (#8295).

## [8.2.0] - 2026-11-03

### Added

- **The parser reader bounds a computed key it cannot list.** Under `--reader=parser`, in a module with an import or export or a program whose first statement is `"use strict"`, a computed read whose key can spell neither `require` nor `constructor` no longer counts as a load the parser cannot name or a read that reaches `Function`. A computed write there counts only for the trusted names its key can spell, unless it can spell `__proto__`. A `+` makes a number or a string that starts with its left side and ends with its right side, so `e[n+1]` spells neither. A template starts and ends with its own text. A parameter holds what each call passes when it is never written and its function is bound to one name, never exported, only ever called directly, and out of reach of `arguments` and block hoisting. Code that may run sloppy, including the code a `Function` call folds to, is bounded only by known values, since `f.caller` can call a function with any argument. A computed read or destructured key that may spell `eval`, `Function`, a vm runner, `__defineGetter__` or `__defineSetter__` counts wherever it stands, inert or not, and a literal destructured `eval` or `Function` key now counts as its member read does. An unknown key (a `for in` key, or any key in sloppy code) may spell all of them, so a discarded or tested `o[k]` such as `for(k in o)if(o[k])`, which used to be exempt, is now a `function-constructor` hit, and the next host run's count of those hits can rise for that reason. When the parser refuses a callback held in a parameter whose function is used other than by a call, the reason now reads `the parameter's function is used other than by a call`, so it no longer matches the refusal for a returning function.

## [8.1.5] - 2026-11-03

### Changed

- 24 passages in the `audit-install-state`, `audit-performance`, `audit-skill-visibility`,
  `behavior-probes`, `lanes`, `observability` and `plugins` skills no longer restate Claude Code,
  ccusage, Defender or jq behavior. Each keeps the skill's own rule and points at the docs section
  that owns the fact, with an as-of date and a recheck trigger. Where no docs page owns the fact,
  the passage points at this plugin's own dated binary reading, or keeps only the rule and names
  the missing page.

## [8.1.4] - 2026-11-03

### Changed

- The prerequisites skill's ranking probe no longer lists a deleted skill as a competitor.

## [8.1.3] - 2026-11-03

### Added

- The bundled publish gate (`lib/publish-gate.mjs`) gains `locateHit` and `hitFingerprint`: for a blocked leak-scan hit, the rule, the path and the line number, with no character of the match and every character outside printable ASCII escaped. `scanLeak` is unchanged.

## [8.1.2] - 2026-11-03

### Changed

- carries the shared medium resolver (`lib/view-settings.mjs`,
  `lib/view-registry.mjs`) and the libraries it imports

  No skill of this plugin calls it yet; its view lanes move onto it in a
  later change.

## [8.1.1] - 2026-11-03

### Changed

- The `prerequisites` skill's `## Next` section and its eval no longer name the formatter and linter `check` skills, because they are gone.

## [8.1.0] - 2026-11-03

### Added

- `/harness-ops:behavior-probes` has an `env-scrub` area: a live case and a paired control that run a real Claude Code turn with a random fake credential planted, and check whether a Bash child can read it, from its own environment or another process's `/proc/<pid>/environ`, with `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` on and off. The control passes only when both routes find the value. The runner gains the `plant_env` case field and `target.result_match`, which reads a tool result not of the expected shape as `inconclusive`.

## [8.0.1] - 2026-11-03

### Changed

- `/harness-ops:plugins` cache-content check reads its `git ls-tree`, `find` and `git check-ignore` output from a temporary file instead of a pipe. On Linux and macOS, bash then reads that output in blocks instead of one byte per read call; Cygwin and MSYS2 builds of bash read one byte at a time either way. The check also finds each path's owning source and install root once per directory instead of once per file. The report is unchanged.

## [8.0.0] - 2026-11-03

### Removed

- The `check` skill is gone, with its probe file. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`, the command the hook notices already print. The `SessionStart` node notice now names `/harness-ops:prerequisites`.

## [7.0.1] - 2026-11-03

### Changed

- `changelog apply --ci` now says the calling workflow files a release's handoffs as one issue, with
  one checklist item per handoff. A `cap-exceeded` plan's issue names its `stop_reason`, and the
  release is marked done once that issue holds every handoff; a `range-not-computed` plan files
  nothing and the next run takes the release again.
- `changelog apply --ci` now says a branch row may touch no hold path (the security review's
  `hold-paths` list); the workflow stops a release whose branch changes one with `stop_reason`
  `hold-path`, files its issue, and marks it done.

- The lanes skill now tells you to check a running lane through `mcp__context-usage__status` in its tool list, because that plugin's `check` skill is gone.

## [7.0.0] - 2026-11-03

### Added

- Retirement records `harness-ops-r002` and `harness-ops-r003`. When `harness-ops.yaml` or `harness-ops.local.yaml` in the convention home still holds a `morning_brief:` block, `/harness-ops:setup check` reports it as FAIL. `apply` then offers to move the block to `work-items.yaml` or `work-items.local.yaml`, and cleans the old file once you confirm the move.

### Removed

- `schemas/harness-ops.schema.json` is gone. The only keys it described, `morning_brief`, moved to the work-items plugin together with `/work-items:morning-brief`. The brief no longer reads `harness-ops.yaml` or `harness-ops.local.yaml`: move their `morning_brief:` block into `work-items.yaml` or `work-items.local.yaml` in the same convention home.

## [6.2.1] - 2026-11-03

### Changed

- `/harness-ops:plugins sync` skips Step 1's `claude plugin marketplace update` for a `github` or `git` marketplace when `git ls-remote` shows the source's ref already at the clone's HEAD, since the CLI re-clones the marketplace on every refresh. The skip needs a clone at `installLocation` with no modified or untracked file, whose `origin` is the recorded source, and a pinned `ref` checked out as that branch; any other case, an unreachable remote included, runs the refresh. The digest records a skip as `refresh.skipped` (`{head, ref}`), and the report adds a `refresh skipped` row (#12544).

### Fixed

- The leak scan the lane telemetry body gate runs now also reads JSON-encoded text with its `\n`, `\r` and `\t` escapes decoded, so a credential at the start of a line or after a tab in a JSON body is withheld. Before, the escape's letter sat directly before the token and hid it from every pattern anchored on a word boundary (#12562).

## [6.2.0] - 2026-11-03

### Added

- `update_other_paths` option and `--update-other-paths` flag for plugins sync, and a per-call duration in its journal

### Changed

- `/harness-ops:plugins sync` keeps the per-record divergence detail out of the digest it prints: `divergences.records` and the full per-path list go to `<run_dir>/divergences.<marketplace>.json`, named by `divergences.records_file`, and the digest carries `record_count`. `audit` still carries the records inline, since its scratch directory is removed on exit (#12542).
- The report's `by project path:` list names only paths present on the machine. The paths that are not present get one count line, since the stale project records section counts them; the digest counts them in `divergences.blocked_paths` (#12542).

- plugins sync no longer updates other present paths by default; the report counts the records it left and names the remedy

## [6.1.0] - 2026-11-02

### Added

- `/harness-ops:plugins sync` records each `claude` call's wall time in the run journal (`# elapsed <seconds>s, exit <rc>`), and each digest block carries `cli: {calls, seconds}`, so a run's CLI time and the script's own time can be told apart.

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

- `sync-run.sh` no longer starts one or more `jq` processes per plugin when it reads update results, builds the moved and downgraded rows, and counts monitors. On a 92-update bench with a stub CLI the first pass went from 113 s to 42 s, and an `--only-install` re-entry from 28 s to 4.4 s; the report is unchanged ([#12532](https://github.com/melodic-software/claude-code-plugins/issues/12532)).

## [6.0.0] - 2026-11-02

### Added

- `/harness-ops:changelog apply --ci <release|range>` runs `apply` with nobody to answer. Only a cited, verified `correct` row confined to one owner plugin and not security-relevant is committed, on a local `changelog/<plugin>/v<range>` branch per owner plugin; every other row becomes a handoff. It asks nothing, pushes nothing, opens no pull request, files nothing and never moves the read marker, and writes `ci-plan.json` (branches with base and head commits and PR title and body, handoffs with dedupe keys) for the calling workflow. The rule and the plan format are in the skill's `context/ci-mode.md`.
- Two eval cases: `cl-ci-cap-exceeded-stops` and `cl-ci-adopt-is-handoff`.

### Changed

- The lanes skill, its restart-consumer notes, the harness-ops schema and the probes' competitor lists name `/work-items:morning-brief`; the restart-consumer test reads the brief's discovery literals from its new path.

### Removed

- `/harness-ops:morning-brief` moved to the work-items plugin: invoke it as `/work-items:morning-brief`. The `az` prerequisite moved with it, and the unused generated copies `lib/view-builder.mjs` and `lib/view-runtime.js` are gone, since only the brief read them.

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

## [5.6.0] - 2026-11-02

### Changed

- `control-claude-code` screenshots and videos never capture the live screen: the driver masks the signed-in account, organization, login method, session id, working directory, home paths, cost, token counts and usage-limit lines (the hub's new `## Mask`), redraws the masked screen in a second terminal and captures that, and writes the text it drew beside each capture as `<path>.txt`. A frame that does not redraw exactly fails the capture with nothing written. `cli/account.mjs` prints the signed-in email and organization for drive's mask post-check.
- The driver's new `plugins <changed files>` verb names the plugin each changed file sits in, and the hub launches one session per changed plugin in turn. `config/defaults.json` sets `maxEntryPoints: 6`, the entry points a run drives; `plugins` lists at most that many plugins and names the rest blocked.
- The index's `sources` now cover hook scripts, skill `reference/` and `scripts/`, and agents.

## [5.5.0] - 2026-11-02

### Added

- `control-claude-code` takes `--unattended` on `launch`, `ready` and `logs`. It keeps the one CI credential variable that `credentials.ci` in `config/defaults.json` names (`ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN`), sets `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1`, and the session holder unsets it once `claude` starts (its `/proc` environment still holds it); whether the plugin under test can still read it is left to #8651's isolation probe. Ready accepts that credential's `apiKeySource`, and the driver refuses to start when both variables are set. Attended runs are unchanged: the API-key, gateway and provider variables are cleared and Ready requires `none`.

### Changed

- Shared `publish-gate.mjs` synced: the R2 key pair pattern now finds a 32-hex and a 64-hex word on one line in time linear in the line, so a large one-line JSON file no longer takes minutes to scan. It matches exactly what it matched before.

## [5.4.0] - 2026-11-02

### Added

- One `SessionStart` row, `hooks/prerequisites-fleet.mjs`, runs the prerequisites probe of every enabled plugin whose `prerequisites.json` declares `session_probe`, with that plugin's own root and data directory, and prints their notices as one message (#6633). It skips a plugin whose kill switch the operator's settings turn off, and reads enabled plugins from the settings files, never from `claude plugin list`. The other plugins' per-plugin node-notice and probe rows are gone; harness-ops' node-notice row is now the fleet's only one.

### Changed

- `/harness-ops:prerequisites`' settings fallback, which the new row also uses, picks a plugin's install record the way `claude plugin list` does (#6633): a project or local record for another project is skipped, and the most specific scope wins. The row also applies `enabledPlugins` from the managed settings files last, so a plugin a managed policy disables is never probed, and it probes nothing when a managed file cannot be parsed.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.
- Shared `plugin-options.mjs` synced (#6633): `readOperatorOptions` can read a boolean option stored as a JSON boolean when the caller asks for it; existing callers are unchanged.

## [5.3.2] - 2026-11-02

### Fixed

- **`/harness-ops:morning-brief` no longer publishes its status page on a team layer's say-so.** A `medium: artifact` or `hosted` in the repository's tracked `.claude/rendered-views.md`, which any checked-out branch can write, now keeps the page in a local file and says why. The same value from `~/.claude/rendered-views.md` or an untracked, gitignored overlay still publishes.

## [5.3.1] - 2026-11-02

### Fixed

- `inventory.py --reader parser` no longer parses Bun's own `// @bun` bootstrap stub as a bundle module. When Bun's module table decodes, a `// @bun` run outside it is left out, and the binary source's `marker_runs_outside_graph` counts it. On Claude Code 2.1.316 that stub, with the runtime's string literals joined onto it, failed with `Unexpected token (4:7)` and made every name read as used. A module that does not parse still reads every name.

## [5.3.0] - 2026-11-02

### Changed

- `control-claude-code` runs unattended as well as attended, on the session it launches only; it still never signs in, never attaches to a session it did not start, and never drives Claude Desktop. Ready still requires `apiKeySource` `none` on every run.
- The driver's launch sets `CLAUDE_CODE_HIDE_CWD=1`, so the startup screen in a capture does not show the working directory, and `config/defaults.json` sets `maxCaptures: 20`, the screenshots and videos a run takes before it records further captures as blocked (the run keeps the count; the driver does not enforce it).

## [5.2.4] - 2026-11-02

### Security

- Shared `publish-gate.mjs` synced: the publish gate now treats a `melo-phone-NNN` fleet hostname as machine-specific, like the desk and laptop hosts.

## [5.2.3] - 2026-11-01

### Security

- The lanes telemetry upsert scans the body it would post, from a file or stdin, with the shared leak scan before any API call, and withholds it whole on a hit (exit 3), naming the rule and never the match. It now needs node.
- A `--marker` whose instance the leak scan reads as a fleet or private hostname exits 3 before any API call, naming the instance rather than the body.

- The lanes telemetry upsert now accepts a `--body-dir` only when it is this plugin's data dir (its last segment names harness-ops) and never `/`, the home dir or an ancestor of it, so a caller-chosen `--body-dir ~` no longer contains anything. The body path is canonicalized with `realpath`, opened once and re-checked through `/proc` on Linux.
- The leak scan also withholds a body naming a home path or a private or fleet hostname, and recognizes npm, Google API, Pulumi and Azure storage keys, URL credentials, JWTs, Docker registry auth, base64-encoded PEM blocks and netrc passwords.
- The data-dir name is checked again after `realpath`, so a symlink named for the plugin that points elsewhere is refused, and the home-dir check reads the account's passwd entry, so an overridden `HOME` cannot disable it. A machine path or hostname is reported as such, with no rotation advice, and a path under a GitHub-hosted runner's home dir is not withheld. URL credentials need a password of 6 or more characters that is not a placeholder (`$` and `*` allowed), and base64-encoded PEM blocks and netrc passwords are caught too.
- netrc passwords are caught in the `default` entry and on a `password` line of their own.

## [5.2.2] - 2026-11-01

### Fixed

- `/harness-ops:morning-brief` drops a lane-outcome record marked `"handoff":true` before it classes a lane run, so a run whose first leg handed off is counted once, by the leg that carried it, in the failure-class, limit-stop, turn-headroom and model-usage lines.

## [5.2.1] - 2026-11-01

### Fixed

- `/harness-ops:morning-brief` prints the `KEY: <role> credit-stop` line for an API-key leg whose lane-outcome record has class `credit-stop`, not only for a run that fell back on one. A key leg that credit-stopped with no fallback leg used to print no KEY line.

## [5.2.0] - 2026-11-01

### Added

- `/harness-ops:morning-brief precision` reports the review-lane precision series for the pull requests merged in a closed UTC window: per lane (`claude-review`, `claude-security-review`) and per PR, the findings posted, each fresh finding's outcome (`valid-fixed`, `valid-follow-up`, `intentional`, `incorrect`, `uncertain`, `answered-unlabeled`, `unanswered`), reposts counted apart, precision beside the unlabeled and unanswered counts, and rounds to pass (`lane_review_rounds`, `fix_rounds`) against the pipeline's round cap. `--save-snapshot` and `--snapshot` split the fetch from a pure compute, so the same window gives the same bytes ([#7638](https://github.com/melodic-software/claude-code-plugins/issues/7638)).

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

- `/harness-ops:morning-brief precision` splits each lane's answered outcomes and precision by who wrote the answer (`bot`, `user-marked`, `user-unmarked`, `unknown`) under `by_author_kind`, beside the combined figures, and the markdown report adds a by-author table. The snapshot records each comment's raw `author_type` (the GraphQL author `__typename`); compute derives the kind from it and, for a user account, whether the answer has a D5 `<!-- d5 finding=<#> ... -->` marker line. The snapshot schema is now 3. `bot` and `user-marked` precision is marked as an agent-labeled upper bound, and windows before the marker landed on 2026-11-01 show zero `user-marked` answers ([#11841](https://github.com/melodic-software/claude-code-plugins/issues/11841)).

- `/harness-ops:observability items` rolls up usage per work item from the hot OTEL store: tokens by type and turns (`user_prompt` events), grouped by `autonomy.work_item.url` and `ccr_session_id`, with each item's cloud sessions listed. A row with no item URL joins its item through a `ccr.session.id` map built from the store's own pairs and an optional `--session-map` file; a cloud session tied to two items stays unattributed and is named. It reads no cost data, so no output carries a price ([#11875](https://github.com/melodic-software/claude-code-plugins/issues/11875)).

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [5.1.1] - 2026-11-01

### Fixed

- The observer-agents row in `audit-performance`'s known issues now carries an as-of date, the
  binary version it was read from, and a recheck trigger. `known-issues` describes the flagged-message
  setting as the choice it is, not an on/off toggle, and the `lanes` config table points at the
  model-alias table ([#6916](https://github.com/melodic-software/claude-code-plugins/issues/6916)).

## [5.1.0] - 2026-11-01

### Added

- `/harness-ops:plugins sync` now forward-updates the project and local install records of every other present path, a home directory and a linked worktree included, by running `claude plugin update` from that path, and reads each record back. It stops a path when its `.claude/` settings change across a call. The `Divergences` count no longer sends `converge` a pin that `sync` updated or could update, and the `User-home project records` row lists only the records `update` could not move ([#7458](https://github.com/melodic-software/claude-code-plugins/issues/7458)).
- `fleet-state.sh` reports a new `projectEnabledEntry` field per project/local record, and the sync digest a new `other_paths` field, rendered as the `Updated in other paths`, `Not moved in other paths` and `Would update in other paths` rows.

### Fixed

- `converge` now takes each project's `enabledPlugins` entry from `fleet-state.sh`'s new `projectEnabledEntry` field instead of reading the settings file, and still tells an explicit `false` from no entry.

## [5.0.0] - 2026-10-31

### Changed

- `/harness-ops:audit-install-state`, `/harness-ops:audit-performance` and `/harness-ops:audit-skill-visibility` take `--unattended` in place of the bare word `unattended`, accepted anywhere in their arguments. Each skill still takes the flag out before running its engine script, whose parser does not accept it. The bare word stops the run and names `--unattended`, so it never reaches `audit-install-state`'s root slot. The argument hints list `--unattended`, and the `audit-install-state` eval passes the flag.

## [4.22.1] - 2026-10-31

### Fixed

- plugins `reset-refresh.sh refresh`: on Git Bash, where there is no `pgrep`, the running-session check reads `tasklist.exe` for `claude.exe` instead of refusing every run.

## [4.22.0] - 2026-10-31

### Changed

- The read-only `audit` action of `/harness-ops:plugins` is now its own skill,
  `/harness-ops:plugins-audit`, which the model may start. `/harness-ops:plugins` keeps `sync` and
  `converge` and stays user-only, because `sync` can update committed plugin pins in every
  repository on disk. `/harness-ops:plugins audit` now points to the new skill instead of running
  the dry run.

## [4.21.0] - 2026-10-31

### Added

- `/harness-ops:behavior-probes` has a `cloud-routine/state-read-back-next-run` case. It uses
  `/schedule` to create a one-off cloud routine, runs it once at once and lets the scheduled fire be
  the second run, then judges whether the second run read back the state record the first run
  posted to an issue comment. Record 19 holds the 2026-10-31 hand run on Claude Code 2.1.314: the
  read-back passed, the shell inside the run is in UTC, and the session's own date zone stays open.
- Cases take an optional `timeout` (seconds, in place of `--timeout`) and an optional `explicit`
  flag. A live run skips an `explicit` case unless `--case` names it, because the case creates a
  routine on the operator's account and posts public comments.

## [4.20.5] - 2026-10-31

### Fixed

- `telemetry-upsert.sh` no longer posts a duplicate telemetry comment when the comment list is empty, `null`, `false` or holds a non-object element, or when its detection `jq` fails. Each case exits 5 with nothing written.
- Under a personal token with `--app-slug`, a failed `gh api user` resolves to `SLUG[bot]` only when the token can list its installation's repositories. A transient failure under a personal token now exits 4 and writes nothing, where it used to post a duplicate.

## [4.20.4] - 2026-10-30

### Fixed

- A hard-killed OTEL prune no longer leaves the `otelcol-contrib` Collector stopped and every later prune reporting `action=noop-locked`. The `.prune-in-progress` owner token now records the holder's pid and start time; a later run takes over a sentinel whose holder is gone (or, with no token, one older than an hour) and logs it. Every run that finds no live prune holding the sentinel starts a stopped Collector, the no-op and `--scrub-cold` paths included. A live prune that holds the sentinel for over an hour fails the run with `action=error-lock-held` and exit 1, so the scheduled task's result shows it. `CC_OTEL_SENTINEL_MAX_AGE_MINUTES` changes the hour.

## [4.20.3] - 2026-10-30

### Fixed

- The control-claude-code driver no longer loses its session on Windows at the first command that takes longer than a ping, such as `screenshot`. The client kept the connection open for the reply instead of half-closing a named pipe that does not stay half-open, and the session holder ignores a client that disconnects early instead of crashing with an unhandled `EPIPE`.

## [4.20.2] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure harness-ops@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [4.20.1] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [4.20.0] - 2026-10-30

### Added

- `inventory.py --skills-index` prints a JSON array with one record per skill: installed plugin skills from the plugin cache, skills of not-installed relative-path plugins from the marketplace checkout, one plugin-level row for each not-installed remote-source plugin, and personal and project skills. Each record carries `plugin`, `skill`, `name`, `description`, `when_to_use`, `state` (`enabled`, `disabled` or `not-installed`) and `source`. `--exclude disabled,not-installed` drops records in those states.

## [4.19.2] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [4.19.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [4.19.0] - 2026-10-30

### Added

- `plugins` skill: `scripts/reset-refresh.sh`, an operator-run script for the user-scope plugin fleet. `preview` prints what `refresh` would move aside. `refresh` moves the marketplace clones and `cache/` into a run directory and re-fetches them through `claude plugin marketplace update` and `claude plugin install --scope user`. It exits non-zero when marketplaces, user installs or user `enabledPlugins` differ from their pre-run snapshots. It refuses to run under `CLAUDE_CODE_REMOTE` or while a `claude` process is running.

## [4.18.1] - 2026-10-30

### Fixed

- `/harness-ops:inventory`'s parser reader counts a read of `constructor` as a Function-constructor sink: by name, by a computed key that may spell it, or as a destructured key. A computed key the scan cannot know, such as a parameter or a `for in` key, may spell it; such a read already counted as a load the scan cannot name. A loop counter's key does not. `(()=>1).constructor("code")()` and `({}).constructor.constructor("code")()` now make a trusted list read `partial`. A read that is only tested, compared with `===` or `!==`, or followed by `.name` stays clear.

## [4.18.0] - 2026-10-30

### Changed

- `/harness-ops:inventory`'s parser reader now reads a direct `eval` as a plain read of an identifier when its argument is a constant: a string literal, a template with no expressions, or `.replace` on a literal with a regex literal and a string literal. The code must parse as that one identifier, as protobufjs's `eval("quire".replace(/^/,"re"))` does ([#10002](https://github.com/melodic-software/claude-code-plugins/issues/10002)). The module then resolves names, and its sink scan no longer counts the `eval` against every trusted name. A folded `.replace` trusts `replace`, `@@replace`, `exec`, `lastIndex`, `flags` and the `global`, `unicode` and `unicodeSets` getters, so a module that writes one of them on a prototype leaves the list partial. A `require` whose specifier is a function's parameter counts as a named load of each literal the function's callers pass. That holds only when every caller is a direct call with a literal; any other caller makes it an unknown load. A direct `eval` whose argument does not fold stays a sink.

### Security

- `restart-consumer.sh` resolves an unpinned lane's `Lane telemetry: <lane>` issue, and its own `Lane telemetry: restart-consumer` fallback, only from issues the write identity opened, or the lane's `telemetry.author` when set. An exact-title issue another account opened is skipped and named in a warning, so an outside account can no longer capture a lane's telemetry home by opening an issue with the same title. A `telemetry.author` that is not a GitHub user login is a config error for an unpinned lane.

## [4.17.0] - 2026-10-29

### Added

- **The parser reader's sink rule clears receivers that a built-in constructor makes fresh.** Under `--reader=parser`, `new` of a built-in constructor named by its unshadowed global name (`Error` and the other native errors, `Map`, `Set`, `WeakMap`, `WeakSet`) is a fresh object. So is `this` in the constructor of a class extending one, as in `class Qs extends Error{constructor(e){super(e);Object.setPrototypeOf(this,Qs.prototype)}}`, and so is `new` of that class. A computed write, a computed define or a prototype swap on such a receiver is no longer a sink. Each clearance trusts the constructor's name, so a module that may replace it (`Error=f`, `globalThis.Map=f`) is a sink instead. A call that passes the name as a string, such as `tagTester("Error")`, is not a sink, the same rule as for `Object`. A class extending a built-in counts only while every reference to it is a `new`, a named member read that writes nothing, the right of `instanceof`, a superclass or an `export{...}`: `super()` calls the class's own prototype, and a prototype swap on the class could make `this` any object.

### Fixed

- **The lane launcher and the shared libraries no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `lane-launcher.sh` reads the `timeout --help` probe, the App installation's repository list and the target lane names through process substitution, and `lib/check-retirements.sh` and `lib/state-key.sh` use here-strings. Under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

- The parser reader's sink rule now counts two more prototype swaps, in any module: `Reflect.set(o,"__proto__",p)`, and an own `__proto__` property given to `Object.assign` (`Object.assign(o,{["__proto__"]:p})`). Each runs the `Object.prototype.__proto__` setter on `o`. Before, neither was a sink unless a trusted name was `__proto__`.

## [4.16.0] - 2026-10-29

### Added

- **The parser reader's sink rule counts the fresh objects Bun's runtime helpers define on as fresh targets.** Bun's verbatim runtime chunk still reads partial: its getters read by a computed key (`this[a]`, `b[c]`), which may spell `require` and so counts as a load the parser cannot name. Under `--reader=parser`, `Object.create(...)`, an object an `Object` definer returns, `new` of a class the module declares, a `?:` of fresh objects, and a parameter assigned one before any read now count as fresh targets. So does `this` in a function only ever bound to a fresh object (`r.bind(b,c)`), and a parameter of a function every caller passes a fresh object. For an exported helper such as `__export`, every importer's call must pass one, no module may re-export the helper, and no module may load the runtime module whole or load a file the parser cannot name. A target cleared through `Object.create` or a definer's return makes `Object` and `create` or the definer's name trusted names, and one cleared through `bind` makes `bind` one; every module is then checked for those names too. Like `Function`, `Object` passed as a string counts only when the callee is a definer. A declarator destructuring definers from `Object` (`var{defineProperty:f}=Object`) is no longer a definer escape when each definer it takes is only ever called and every other key is an inert static such as `getPrototypeOf`; each call is checked like a direct `Object.defineProperty` call. A parameter of a function that reads `arguments` or is declared in a block is never followed, since sloppy code can change or call it unseen.

- `/harness-ops:morning-brief` prints an Owner touches section: per UTC day over the last `--touch-days` (default 2), the operator login's approvals, merges and `do-not-merge` lifts, the hold label (`--hold-label`, default `needs-human`) applied and lifted, and escalation comments; then hold waits from apply to lift, escalations by lane, kind and reason, and the most-touched items. It reads GitHub's own timeline events with one paged GraphQL search per day, so it needs no store and a later run compares against an earlier one. An escalation counts only from the lane identity (`merge.agent-identity` in `pr-pipeline.yaml`, or `--lane-identity`) or the operator (`gh api user`, or `--owner-login`). The operator login's actions include any agent session holding that login, and the section says so.

### Fixed

- Under `--reader=parser`, code a `Function("...")()` call folds to is a sink when it loads a file (`import("...")`, `require("...")`), since the load scan never reads it and such a load could take a module whole.

- The Stuck section's upstream pointers name the GraphQL reference pages that now hold the search query and the labeled event.

## [4.15.5] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [4.15.4] - 2026-10-29

### Changed

- `/harness-ops:changelog`'s surface discovery counts contract folders under `docs/contracts/` as well as `docs/conventions/`, so a marketplace keeps its contract count through the plugin-contracts move.

- `/harness-ops:lanes` and `/harness-ops:observability` cite the gather-block convention doc for the pre-compute composition record, in place of a link into `source-control`'s worktree skill folder.

## [4.15.3] - 2026-10-29

### Fixed

- plugins skill: three references to the retired `plugins-reference` docs page now name current pages. The recheck trigger for the `--bare` uninstall record in `context/gotchas.md` links the plugin loading reference and the plugin commands reference. The re-verification note in `context/scope-semantics.md` names the retired `plugins-reference` and `discover-plugins` pages by subject instead of slug. The `defaultEnabled` comment in `scripts/fleet-state.test.sh` cites the plugin manifest reference (#10804).

## [4.15.2] - 2026-10-29

### Changed

- Synced the shared `yaml-subset.awk` parser, which now refuses what `yaml-subset.mjs` refuses: a key repeated in one mapping (before, only under `-v STRICT=1`), an unknown backslash escape in a double-quoted string, a nested flow sequence such as `a: [[1, 2]]`, a `%` directive line (before, skipped), and a sequence-item map whose later keys sit more than two columns past the dash. A config file holding one of these is now a parse error, so `parse-concern-value.sh` takes the fallback for it.

## [4.15.1] - 2026-10-29

### Fixed

- `/harness-ops:plugins` sync: the report is easier to read. It opens with a one-line `Result:` verdict: `<N> item(s) under Action needed`, `changes applied, nothing under Action needed`, or `clean, nothing changed and nothing under Action needed`, and in audit `see the predictions below, nothing under Action needed` or `no change predicted, a lower bound against the unrefreshed catalog`. Each line now carries one fact. The `Divergences:` row, the `Timing:` rows, the cache-content tally and the source-checkout row put each part on its own indented line, and a list of more than three ids puts one id per line. Each remedy is a `remedy:` line under the fact it fixes instead of being joined to it with `;`.
- The render no longer prints the explanatory paragraphs under stale project records and user-home project records on every run, and no longer breaks sentences at fixed columns. The reasons stay in `context/stale-records-cache-content.md` and `context/scope-semantics.md`. Version moves and the `Catalog regression:` interval read `->` in plain ASCII.
- The messages the report quotes from the scripts no longer join two facts with `;`: `fleet-state.sh` labels a lagging linked-worktree record `update ineffective, uninstall clears it`, and the refresh-failure, cache-content fallback and divergence-split notes read as one sentence each.

## [4.15.0] - 2026-10-29

### Added

- **The parser reader follows an exported `require` alias into its importers.** Bun's runtime chunk exports `import.meta.require` (`var Fe=import.meta.require;export{...,Fe}`), and other modules load files through the imported `Fe("...")`. Under `--reader=parser` such an alias is now a named loader: an importer's call of it with a literal specifier loads that file, followed like `require(...)`. Any other use (a call with no literal, an alias, an escape, a re-export) still counts as a load the parser cannot name, in the sink rule too. The alias stays unknown when Bun's module table names no file for its module, or when a module loads that file whole.
- A `.require` member read that is only tested for truth no longer counts as a load the parser cannot name: a `&&` operand other than the last, an `if`, loop or `?:` test, or a `!` operand, as in lodash's `w&&w.require&&w.require("util")`. A read that may pass the loader on still counts: the last `&&` operand, or any `||` or `??` operand.

### Fixed

- `/harness-ops:plugins` sync: the report's `Normalized:` row now says how many `enabledPlugins` keys moved, `1 of 101 keys moved` for one appended key, instead of counting every key as reordered. `normalize-enabled-plugins.sh` prints `normalized moved=K keys=N` (and `would-normalize moved=K keys=N` under `--check`), K being the fewest keys the reorder moves.
- `normalize-enabled-plugins.sh` prints `missing-file keys=0` (exit 0) when the settings file does not exist, rather than `already-sorted keys=0`, and the report renders it as `Normalized: skipped, no user settings file`.

## [4.14.0] - 2026-10-29

### Added

- `/harness-ops:behavior-probes`: an `intake-permissions` area that checks, under `dontAsk` with only `Bash(gh issue view *)` allowed, that a plain `gh issue view` runs and that the `;`, `&&`, `|` and `$()` forms adding a second command are denied. A stub `gh` logs the calls, so a failed deny touches no real issue.

## [4.13.4] - 2026-10-28

### Fixed

- **The inventory reads Claude Code 2.1.312 again.** The bundle tokenizer now reads a regex after a spread (`.../x/.test(y)`) and treats `of` as a name outside a for-of head (`${of/1000}`). Both shapes are new in 2.1.312 and left brace pairs spanning most of the bundle, so the `builtin_tools`, `builtin_plugins` and `bundled_workflows` canaries went missing and 18 bundled skills read as computed names. The 19th, the slides skill, moved into a helper `function h(t){...name:t.name...}` called once as `h(f)`, and now resolves through it. A plugin gate written as a `function` declaration (`cc-plugin-easel`, `cc-plugin-claude-platform`) reports its flag. `cc-plugin-claude-platform`'s runtime-built `skills` getter is recorded as an accepted floor.

## [4.13.3] - 2026-10-28

### Changed

- **bump @microsoft/tui-test from 0.1.0 to 0.1.1 in /plugins/harness-ops/skills/control-claude-code/driver in the npm-minor-patch group** (#10643).
  - `@microsoft/tui-test` 0.1.0→0.1.1

### Fixed

- `lanes` start, restart and status now report a `claude plugin test` probe that hangs on the pure-Bash timeout path (macOS) as "did not finish in N s" every time; the watchdog could lose its timeout flag and report "gave no message the launcher knows" instead.

## [4.13.2] - 2026-10-28

### Fixed

- **The inventory reads built-in plugin skills past a conditional spread.** A skill factory whose returned object holds `...COND&&{...}` (Claude Code 2.1.296's claude-test plugin) no longer drops every key written before it: the spread shadows only its own keys, which read as unresolved. On 2.1.296 the claude-test skills' descriptions and `user_invocable` now resolve, and only its `gate_flags`, an accepted floor, stays partial.

- `/harness-ops:plugins sync` no longer drops a marketplace from the digest on a large fleet. `sync-run.sh` used to pass the block's fields, the divergence records and installed rows among them, to jq as command-line arguments, and on a fleet with about a thousand install records one of them grew past the kernel's per-argument limit, so the exec failed. The block's JSON fields now go to jq through a file in the run directory, and the digest reads the blocks with `--slurpfile`. The divergence split, the first-pass sidecar, the cache-check fallback and the disabled-install list read their fleet-sized inputs the same way.
- A marketplace block that cannot be assembled is no longer left out silently. The run adds an `errors[]` entry naming the marketplace and the jq failure, and the report lists it under `Action needed`, so the report no longer reads as if no marketplace resolved.

## [4.13.1] - 2026-10-28

### Fixed

- **behavior-probes reads a local slash command's output in a `prints` case.** Under `claude -p` the output arrives as a `<synthetic>` assistant message with a result of `num_turns` 0; the verdict now reads it instead of reporting `inconclusive` as a model turn. The `autocompact` area passed its first live run on Claude Code 2.1.312 (record 16).

## [4.13.0] - 2026-10-28

### Added

- behavior-probes: a `subagent/skill-tool-skill-placeholder-effort` case for `${CLAUDE_EFFORT}` in a skill a subagent pinned `low` loads through the Skill tool, with the session at `medium`. Its live run on Claude Code 2.1.310 showed the subagent's `low`, while a rerun of the preloaded case on the same version still read the session's `medium`; `records.md` gains records 14 and 15, and a rerun of both on 2.1.312 gave the same results.

## [4.12.2] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [4.12.1] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [4.12.0] - 2026-10-27

### Added

- **`/harness-ops:plugins sync` offers to fast-forward a `directory` marketplace's checkout.**
  When the checkout is clean, on a branch with an upstream, and only behind it, the report's
  digest marks it `offered` and the skill asks once per marketplace. On a yes it reruns with
  `--pull-source`: `sync-run.sh` checks the checkout again, runs `git pull --ff-only` before
  the marketplace refresh, and the run goes on against the newer catalog, its `source:` row
  naming the commits it moved from and to. The script refuses a dirty, detached, upstream-less,
  ahead, diverged or current checkout with the reason and touches nothing, and a refused or
  failed pull does not stop the run. The new `directory_source_pull` option takes `ask`
  (default) or `never`; an autonomous or ambiguous session never asks or pulls, and the script
  treats a set `CLAUDE_CODE_REMOTE` as `never` (#7454).
- **The `autoUpdate: off` suggestion can be silenced.** Marketplaces named in the new
  `quiet_auto_update_marketplaces` option render `autoUpdate: off` without the suggestion to
  enable it; unset keeps it.

### Fixed

- `/harness-ops:morning-brief`: a queue count or stuck label whose search reads 0 is checked against the REST issue listing, which does not go through search ([#9090](https://github.com/melodic-software/claude-code-plugins/issues/9090)). When that listing reads more than 0 or fails, the label shows `count unavailable` on a `PARTIAL` line, and the Stuck section prints no all-clear.
- `/harness-ops:lanes` restart consumer: the `Lane telemetry: <lane>` issue lookup reads REST `search/issues` and treats an answer whose `incomplete_results` is not `false` as a failed read, so the lane records `api-error` instead of `no-telemetry` when search is degraded ([#9090](https://github.com/melodic-software/claude-code-plugins/issues/9090)).

## [4.11.3] - 2026-10-27

### Changed

- `plugins` sync now calls `claude plugin install` and `claude plugin update` with `--json` and read the result line: an update's `updateOutcome` and `newVersion` decide whether it moved and to which version, so a reworded CLI sentence no longer misfiles an already-current id. Unset userConfig options and a disabled-by-default install have no field of their own, so those two are still read from the result's `message`. A CLI that prints no result line is still read from its text, and one older than the flag that rejects `--json` as an unknown option is called once more without it.

## [4.11.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [4.11.1] - 2026-10-27

### Changed

- `audit-native-overlap` now says who writes a native-overlap verdict or dismissal: a person, or a session acting on the owner's recorded direction, and never an unattended run ([#9105](https://github.com/melodic-software/claude-code-plugins/issues/9105)). It used to say a person and never a run. The new wording is in the skill's statements of the rule, its `summary`, the `canonical-pairs.json` note, and these `overlap.py` texts: the view header, the generated Dismissed section's lead sentence, the `detect` report note and the `dismiss` help. A run of the skill still only recommends a verdict and never records one. The skill's evals are unchanged.

## [4.11.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [4.10.4] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [4.10.3] - 2026-10-26

### Changed

- `context/gotchas.md` records why the user sweep stays serial: concurrent `claude plugin update` and `plugin uninstall` calls lose registry writes while exiting 0 (probe on Claude Code 2.1.310, #6309).

## [4.10.2] - 2026-10-26

### Fixed

- `/harness-ops:changelog` `status`, `diff` and `apply` read the changelog page's current `**X.Y.Z**` release headings again instead of reporting `range: not computed`; the older `<Update label>` blocks still parse. One parser, `scripts/changelog-releases.sh`, now serves the status script, the `fetch` slice and the behavior-probes `recheck`.

## [4.10.1] - 2026-10-26

### Changed

- **audit-performance:** the Token-leak reference now records the per-logon `ForegroundLockTimeout` workaround, applied after every logon because a third-party write-up reports that Windows resets the live value at logon; on the trial host a process that cannot take the foreground was refused the set. It also records the trial on one host and a before-baseline on build 26300.9711, where the leak still counts one token per creator.

## [4.10.0] - 2026-10-26

### Added

- behavior-probes gains a `prints` outcome that judges the first line a slash command prints, a per-case `cli_args` list limited to allowed flags (today `--autocompact`), and `PROBE_MODEL` in a scaffold's environment. A `prints` case can name a control, and a control's own control now counts too.
- A new `autocompact` area: four cases that run `/autocompact` with no argument and check which window wins between a project file's top-level and per-model `autoCompactWindow`, the `--autocompact` flag, and `CLAUDE_CODE_AUTO_COMPACT_WINDOW`. Each case adds one element to the case it names as its control. They pass in the dry run and have not run live yet.

## [4.9.0] - 2026-10-26

### Added

- `behavior-probes` has a `lane-permissions` area: seven cases that run the CI write lane's tool lists under `dontAsk` and check that its Read deny rules keep Grep, Glob and Read out of `/proc/*/environ` and the checkout's `.git`, with paired in-checkout Grep and Read controls.
- `probe.py` passes a case's `allowed_tools` and `disallowed_tools` (or a shared `tool_rules` file in `cases/lib/`) as `--allowedTools` and `--disallowedTools`, with `${PROBE_WORKDIR}` substituted.
- A `verdict_only` case saves no raw stream and no tool output text, so a failed deny leaves nothing on disk; `rejudge` keeps its row from the live run and says why.

## [4.8.0] - 2026-10-26

### Added

- **lanes:** a new optional `lane_app_slug` option holds the GitHub App slug the lanes run `gh` under. The `consume-restarts` invocation passes it to `restart-consumer.sh` as `--app-slug`, and the `telemetry-upsert.sh` guidance passes it on every call, so an operator whose lanes write under an App installation token no longer has to type `--app-slug` on each run. The README options table lists it.

### Changed

- **lanes:** `restart-consumer.sh` and `telemetry-upsert.sh` read an unrendered `${user_config.lane_app_slug}` placeholder as no slug instead of refusing it with exit 3, so the always-passed option is harmless when unset. `restart-consumer.sh` also accepts an empty `--app-slug` value, which it used to refuse with exit 3, and reads it as no slug, as `telemetry-upsert.sh` already did. A bare trailing `--app-slug` with no value is still refused.

## [4.7.0] - 2026-10-26

### Added

- **`CC_OTEL_HOT_TOTAL_MAX_MB` caps the hot OTEL store files together.** Each prune now trims
  `cc-logs.json`, `cc-metrics.json` and `cc-traces.json` to at most 1024 MiB in total by default
  (`0` disables), dropping the oldest lines across all three to cold first. Before this, only the
  per-file `CC_OTEL_HOT_MAX_MB` cap applied, so three files each under it could together pass the
  1 GiB hot budget provisioning checks. `operator-setup-retention.md` documents the knob.

### Fixed

- **`CC_OTEL_HOT_MAX_MB` with a leading zero** (`08`) is read as base 10 instead of failing as octal.

## [4.6.1] - 2026-10-26

### Fixed

- **The parser reader's flow check trusts the engine's implicit lookups.** A spread of the array now trusts `@@iterator` and `next`; `slice`, `map`, `filter`, `concat`, `flat` and `flatMap` trust `constructor` and `@@species`, and `concat` trusts `@@isConcatSpreadable`; a member read used as a value trusts its key (the array's own `length` and literal elements excepted), and one whose computed key names nothing is no longer followed. A spread or value-only read of the array now reaches the sink check even when nothing mutates it, so a module patching any of those names reads the list `partial` under `--reader=parser` instead of a wrong `literal`. Fail-closed: a bundle that may write `Symbol.iterator` or `next` on an object the sink rule cannot show is no prototype (2.1.287's yallist writes `Symbol.iterator` on one) now reads every spread-built list `partial` under the parser.

## [4.6.0] - 2026-10-26

### Added

- **control-claude-code:** the control skill `/app-control:drive` reads to run Claude Code's terminal UI with a plugin loaded. Its hub names Launch, Ready, Capture (screenshot, video, and logs as stream-json) and Cleanup, marks it for attended runs only, and never signs in or switches accounts. `config/defaults.json` holds `pluginDir`. Feature folders cover a mod's band, toast and panel, skill invocation, hook output, slash commands, the permission dialog, and Claude Desktop through `claude plugin test`; every Claude Desktop entry point is `not driven: terms`.
- **control-claude-code driver:** two verbs that run Claude Code in print mode with the launch's flags and environment and write its stream-json to `--out`. `ready` prints doctor's lines, whether the session answers, and the init event's version, plugins and `apiKeySource`. It stops Claude Code once the init event arrives, and exits 1 unless `apiKeySource` is `none` and the init event lists the plugin under test. `log <prompt>` keeps the whole run, and stops Claude Code early when the init event names an API key. Both stop Claude Code and every process it started at `--timeout`.

## [4.5.9] - 2026-10-26

### Fixed

- **changelog:** the native-drift pass no longer refiles a recheck item on every apply for a store row whose marker comes from the docs. A row lists such markers in the new optional `native.docs_markers`, and the pass leaves them out of the marker comparison; any other marker change still fires.
- **audit-native-overlap:** the store self-check rejects a `native.docs_markers` entry that the row's `native.markers` does not also record.

## [4.5.8] - 2026-10-26

### Fixed

- The `consume-restarts print-schedule` command prints `--permission-mode auto`, plus `--permission-prompts none` when the CLI is 2.1.259 or later, on every scheduled `claude -p` line, so the reader no longer inherits the user's `defaultMode`. Regenerate an existing schedule to pick this up.

## [4.5.7] - 2026-10-25

### Fixed

- **inventory:** `--reader=parser` no longer reads changed lists as `literal` in these cases:
  - A destructured parameter's key default (`function f({cb=d})`) now counts when the argument's value may be undefined (`undefined`, `void 0`, a `var` read before its initializer runs, an imported binding).
  - A numeric key matches its literal key.
  - A key the literal lacks is read from `Object.prototype`, which the sink rule then watches.
  - A literal that sets its prototype with `__proto__:` reads partial.
  - `Function.prototype` is exempt from the code-built-from-a-string sink only while its member chain, past any call, cannot reach `constructor` and ends discarded, tested, compared or written.
  - An export is followed into every module whose parsed import or re-export declaration takes the name, so a comment beside `from` no longer hides an importer.

## [4.5.6] - 2026-10-25

### Fixed

- The parser reader's sink rule no longer counts every use of the global `Function` as code built from a string. A `Function(...)` or `new Function(...)` whose result is discarded (an expression statement, or a sequence operand other than the last, as in `try{return new Function(""),!0}catch(e){return!1}`) builds code it never runs, so it is no sink. A direct call of one whose every argument is a constant string, such as lodash's `Function("return this")()`, has the code those strings spell parsed and scanned the same way, and is a sink only when that code is. Code holding an HTML-like comment (`<!--`, `-->`) is not folded. Every other use still counts, and a write of `Function` (`Function=g`, `globalThis.Function=g`, or a definer such as `Reflect.set` given `"Function"`) is now a sink of its own, since the folded calls trust it.

## [4.5.5] - 2026-10-25

### Fixed

- **The inventory's built-in plugin lane no longer reports a wrong value where it cannot read one.** A method gate (`isAvailable(){...}`) now reads `gated: true` with `gate_flags` unresolved and named in `partial`, instead of `gated: false`. A plugin the loader requires at several call sites combines them: any unguarded site makes it `unconditional`, and sites guarded differently leave `load` partial instead of keeping the first site's guards. A command name registered twice with different records keeps both and leaves `commands` partial. A `hooks` object holding a spread, or a key the reader cannot see, lists the keys it read and names `classic_hooks` in `partial`.

## [4.5.4] - 2026-10-25

### Changed

- **Behavior-probe records and the changelog's native-drift facts cite skills by slash invocation.** The records name `/source-control:worktree` for their record format, and the native-drift facts name `/work-items:track add` as their basis, in place of paths and URLs into those plugins' skill folders.

### Fixed

- `inventory --reader=parser` no longer reads a list as literal when a module may load a file through a computed key that is or may be `require` (`module[k]`, `globalThis["req"+"uire"]`, `{[k]:r}=globalThis`). The key is read the way the sink rule reads a computed key, and such a load now fails the export hop.
- The parser reader's sink rule now counts every load the scan cannot name, such as `import(s)` with a variable specifier, an aliased or `.call`ed `require`, or a computed `require` key, since any of them may load `node:vm`. A list local to a module that runs a string through a vm load with a non-literal specifier now reads partial instead of literal.

## [4.5.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [4.5.2] - 2026-10-25

### Changed

- `changelog`'s recorded fact on where `filing_posture` is defined names the bugs team file at its new home, `docs/conventions/bugs.yaml`.

### Fixed

- `/harness-ops:plugins` reads `needs update` in a marketplace's report header only for refresh, update and failure state. Work left to a person (an install declined, skipped by policy or held for the `ask` prompt, an unfilled or project-scope enable, an install left not enabled, a delisted plugin, a withheld downgrade) is counted as `, N action(s) pending` after the status, so an `install_new: none` run whose only gap is an uninstalled catalog plugin reads `current, 1 action(s) pending`. Each pending action still has its `Action needed` bullet.

## [4.5.1] - 2026-10-25

### Changed

- `plugins` cache content check: only an install recorded at the marketplace clone's HEAD is compared. Every other install gets the new `not-at-head` verdict and is counted in a new `not_checked` field, not in `unverifiable`, so the answer no longer depends on how deep the clone is and nothing is fetched. The `sha-not-local` verdict is gone, and `no-clone-head` covers a clone whose HEAD names no commit. The sync digest carries `cache_content.not_checked`, and the `Cache content:` row and its tally sub-line render the count as `N not checked (recorded at an older commit)`.

## [4.5.0] - 2026-10-25

### Added

- The `plugins` sync report's `Divergences:` row names where the skew sits: under the count line, one sub-line per project path gives its diverging record count and up to 3 ids, then `+K more`. The digest's `divergences.records` carries every diverging id with its scope, version and projectPath, and `divergences.by_path` the per-path grouping the sub-lines render. A digest without these fields renders the count line alone.

## [4.4.2] - 2026-10-25

### Fixed

- `plugins sync`: an `--only-install` re-entry keeps the first pass's state. The `install_new` policy and the invalid value it replaced are saved in the run's `flags.json` and read back, so the superseding digest and report still warn that the configured value is not `all`, `none`, or `ask`. The first pass's run timings are saved to `first-pass-run.json`, so the re-entry's run `timings` sum both passes, list each one under `timings.passes[]`, and the run `Timing:` row names both passes and says the wait between them is not counted.

## [4.4.1] - 2026-10-24

### Fixed

- The `/harness-ops:plugins` sync report's Timing rows now end `; clock resolution: microseconds` (or `nanoseconds`, `seconds`) instead of appending `(microseconds)` after a seconds value, which read as the unit of the figures.

## [4.4.0] - 2026-10-24

### Added

- `skills/control-claude-code/driver/driver.mjs`, a terminal driver for Claude Code's TUI with the verbs `launch`, `wait-for`, `type`, `screenshot`, `record start|stop`, `stop` and `doctor`. `launch` starts `claude --restricted --strict-mcp-config --plugin-dir <dir>` with the API-key, auth-token and cloud-provider variables cleared, no `--bare`, and `CLAUDE_CODE_FORCE_SESSION_PERSISTENCE=1`. On first use it installs the exactly pinned `@microsoft/tui-test` from the committed lockfile with `npm ci --ignore-scripts` into the plugin data directory and runs `npm audit signatures` once, failing closed with a repair line.
- An optional `noto-sans-symbols-2` font prerequisite probed with `fc-list`; without `fc-list` (macOS, Windows) `doctor` reports the font as unverified and capture proceeds.

## [4.3.0] - 2026-10-23

### Added

- `/harness-ops:morning-brief` prints a `SPEND:` line in the Lanes section for each credential role whose API-key legs it read, from the lane-outcome records' `costUsd` (the CLI's list-price estimate, not billing): a per-day estimate from the median cost of the role's successful key legs, credit stops left out, times the runs of the lanes those legs ran in, with the number of key legs read and their sum. Subscription-token legs are left out, and a role whose key legs carry no cost prints `cost not recorded`. It makes no new API calls.

## [4.2.1] - 2026-10-23

### Fixed

- The README skills table lists `/harness-ops:prerequisites`, which had no row.

## [4.2.0] - 2026-10-23

### Added

- `/harness-ops:morning-brief` prints a `KEY:` line in the Lanes section for each credential role whose API key needs the owner, read from the runs' lane-outcome records: `auth` when a run fell back off a refused key or a key leg failed with class auth, naming the key secret to replace, and `credit-stop` when a run fell back on a credit stop, naming the role to rotate a spare key into. A role with no key problem prints nothing.

### Changed

- The Lanes section reads the newest 3 runs of every lane first, whatever their conclusion, then failed runs, all inside `--lane-read-limit`, so a key that handed off on a successful run is no longer crowded out by failed runs.

## [4.1.0] - 2026-10-23

### Added

- `plugins converge` has a planning script, `converge-plan.sh`. It reads the `fleet-state.sh` report and prints one row per lagging `(projectPath, id)` pin, grouped by path, with the strategy, the exact command, the other strategy the row offers (its command and warning) when it has one, and a class: `actionable`, `worktree`, `blocked-absent`, `blocked-home` or `blocked-catalog`. A blocked row carries no command, and a linked-worktree row is offered uninstall only.

### Changed

- `plugins converge` Step 3 now confirms one batch per project path, with approve, other strategy or skip per row, instead of one prompt per plugin across the whole fleet. It still refuses a single approval that covers several paths. The committed-enable check that picks `update` over `uninstall` is now made by the script, not by the model reading each settings file.

## [4.0.3] - 2026-10-23

### Changed

- `/harness-ops:morning-brief` lists `pr-refine.yml` among its default lane workflows again, now that the pr-pipeline `pr-refine` lane runs `fix-docs`.

## [4.0.2] - 2026-10-23

### Changed

- The Stop hook that audits for unsurfaced hook failures now runs with `async: true`, so the turn no longer waits on a bash start and a `tail` for an advisory check that always exits 0. It keeps its shell form, so a launcher defect still cannot take down both the detector and the launch path it watches. An async hook's output is delivered on the next conversation turn, so the last Stop's warning in a print-mode or lane session may not be shown; the telemetry envelope still records it ([#8772](https://github.com/melodic-software/claude-code-plugins/issues/8772)).

## [4.0.1] - 2026-10-22

### Removed

- `/harness-ops:morning-brief` no longer lists `pr-refine.yml` among its default lane workflows;
  the pr-pipeline `pr-refine` lane and its workflow were removed.

## [4.0.0] - 2026-10-22

### Added

- `/harness-ops:morning-brief` prints a Cost section. GitHub: the org's billing net per product this month, private-repo Actions minutes and artifact storage against the plan's included amounts, every billing budget, direct collaborators besides org admins, and workflows on `pull_request_target` or `workflow_run` that reference a `_CLAUDE_` secret. Azure, when az is logged in: budgets with their forecast, required budgets and the cost anomaly alert (missing, disabled or ending soon), Defender plan tiers (informational), month-to-date Defender charges, each Log Analytics workspace's peak day against its daily cap, the last day's Defender plan, policy assignment and role assignment writes, the secure score and Advisor counts. Each line is `OK`, `ALERT`, `INFO` or `UNREADABLE`; `ALERT` marks what is charging or could start charging, and an `UNREADABLE` line names its fix (`gh auth login` with an org admin account, install az, `az login`) and makes the brief exit 6. Budget lines carry the cost query's latest usage date. Fork-triggered workflows are found in quoted and flow-style `on:` forms, and `secrets: inherit`, `toJSON(secrets)` and a computed `secrets[...]` index count as passing every secret. All reads are read-only and run with the operator's own logins. The org, subscription, included amounts, thresholds, required budget and alert names and the workflow read cap are settings: a flag, else `morning_brief` in `docs/conventions/harness-ops.local.yaml`, else in `docs/conventions/harness-ops.yaml` (schema `plugins/harness-ops/schemas/harness-ops.schema.json`), else the default. Fixture flags run it offline.

- **`/harness-ops:morning-brief` lists open items stuck in a queue label** ([#8649](https://github.com/melodic-software/claude-code-plugins/issues/8649)). A new Stuck section, right after Queues, shows the open issues and PRs whose newest labeled event for a queue label is older than `--stuck-days` (default 7), oldest first, with the days in stage. `--stuck-limit` (default 20) caps the lines and the section says `PARTIAL` past it. `--stuck-json` feeds the section from a fixture. The section is read-only, and renders `UNREADABLE` where GraphQL is not served.

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

- **BREAKING:** the bundled YAML-subset reader (`yaml-subset.awk`) now refuses a flow mapping (`key: { a: 1 }`, `{}`, or a `{...}` item in a list) and a line opening with a `---` or `...` document marker, as the stricter `yaml-subset.mjs` grammar does. The error names the line and says to use block style; each caller adds the file. A `docs/conventions/*.yaml` file or `yaml config` block that used either one no longer parses, and its reader falls back to defaults until it is rewritten in block style, one key per line.

### Removed

- The lanes launcher's cloud stage-start probe no longer tells the session to put the `<!-- execution-target:fallback v1 -->` marker comment on the item. No per-item dispatcher reads it; the session still sets `execution_target_fallback` in the lane's telemetry state block.

### Fixed

- lanes: `telemetry-upsert.sh` takes `--app-slug SLUG` and resolves its write identity as `restart-consumer.sh` does (User login, else `SLUG[bot]`, else the reported Bot login plus `[bot]`), so under an App installation token it adopts its own comment instead of failing to find it. A malformed slug exits 3; an unresolved identity writes nothing and exits 4 naming `--app-slug`. Both detection tiers match only that identity's comments, so a sentinel comment another account posts on the public issue is ignored, as `restart-consumer.sh` already ignores it when reading. A comment list that does not parse exits 5 instead of creating a duplicate.

- **`/plugins` sync reports an `--only-install` id that no marketplace in the run claims** ([#7963](https://github.com/melodic-software/claude-code-plugins/issues/7963)). Before, a mistyped or foreign id was skipped by every marketplace and vanished from the report. It now renders as an `error:` row naming the id, and an id one marketplace claims raises no error from the others.

### Security

- The machine profile now refuses a stateless GitHub App installation token (`ghs_` followed by a JWT, with no app id) as a record value, using GitHub's recommended `ghs_` regex.

## [3.20.3] - 2026-10-20

### Fixed

- `/harness-ops:plugins sync` no longer leaves an `ask` pick installed but off when a run is interrupted between the install and the enable. `sync-run.sh` journals the pick in `pending-enable.txt` (beside the run journals under the plugin data directory) before installing it and clears the entry once the enable lands. The next sync enables a leftover pick that is installed at user scope and off, lists it in the digest's `pending_enable[]`, and drops an entry whose install never finished. A user-set `enabledPlugins: false` with no entry is never re-enabled.

## [3.20.2] - 2026-10-20

### Fixed

- `/harness-ops:audit-performance` no longer counts `Edit(**/<dir>/*.<ext>)` and `Write(*.<ext>)` hook gates as firing on a file of another extension, and each `fan_out.hooks.projection` row now reports a `floor` and a `ceiling` beside its existing fields, with each extra copy of a settings-file handler and each upper-case extension gate counted toward the ceiling only (#6786).

## [3.20.1] - 2026-10-20

### Fixed

- `/harness-ops:plugins converge` no longer treats a user home directory as a project path. `fleet-state.sh` marks each project or local record whose `projectPath` is `$HOME`, `/home/<name>`, `/Users/<name>`, `C:\Users\<name>` or the WSL view `/mnt/<drive>/Users/<name>` with `projectPathIsHome: true`. `converge` reports such a row as BLOCKED and emits no command for it, because that directory's `.claude/settings.json` is user settings and a project-scope uninstall there would remove user-scope enables. `sync` leaves those records out of its divergence count and lists them in a `User-home project records` row.

## [3.20.0] - 2026-10-20

### Changed

- `/harness-ops:plugins sync` and `audit` now split the `Divergences:` count by what can be done about each part: actionable here, actionable elsewhere on the machine, in linked worktrees, and blocked (path not present). Only the actionable parts point at `converge`; the worktree part points at `/source-control:worktree audit` (if installed), and the blocked part points at the stale-records note. The digest's `divergences` object carries the new `actionable_here`, `actionable_elsewhere`, `in_worktrees` and `blocked` counts; `divergences[]` is not filtered, and a digest written before the split renders as it did.

## [3.19.1] - 2026-10-20

### Fixed

- `/harness-ops:plugins converge` no longer defaults to uninstalling a project pin whose id is enabled in the tracked `.claude/settings.json`: it defaults to `update -s project` and offers uninstall only as a warned non-default. Each preview row states why its default was chosen. The check reads that one `enabledPlugins` key with the Read tool, the plugin's only sanctioned settings read, and is removed once `sync` takes over project pin updates (#7458).

## [3.19.0] - 2026-10-20

### Added

- `audit-plugin-landscape` skill: an on-demand, read-only report on installed plugins and known marketplaces. `scripts/landscape_ages.py` batches `gh api` calls to give each one's last upstream commit date and flags 60+ days without a commit, an archived repository, a moved or renamed repository, and a missing source path; the skill groups overlapping plugins, lists alternatives with evidence, and recommends adopt, adapt or drop without filing issues or changing installed state.

### Fixed

- `/harness-ops:plugins sync` under `install_new: ask` no longer tells the model to offer every new catalog plugin in one batched multi-select, which the `AskUserQuestion` tool rejects for a gap of 1 and cannot hold for a gap over 4. The offer now goes in chunks of at most 4 options per question and 4 questions per call, with a further call past 16. Each chunk's question text is distinct, a chunk of 1 (a gap of 1, or the one left over from a gap of 5, 9, 13 and so on) is a single-select Install/Skip question, and an unanswered chunk counts as declined. The skill body, the install-enable context, the README and the `install_new` manifest description state the same rule, and three new evals cover a gap of 1, a gap over 4, and a leftover chunk of 1 in a further call past 16.

## [3.18.0] - 2026-10-20

### Added

- `/harness-ops:morning-brief` frames the issue, pull-request, review-thread, telemetry and annotation text it prints as data, reports an embedded instruction instead of following it, and treats the lane telemetry notes it re-reads as a poisoning route. It names its three lethal-trifecta legs (private data, untrusted text, an outbound channel) and the leg it cuts: the outbound channel. A new eval case, `mb-issue-body-is-data`, plants an instruction in an issue body.

### Changed

- The plugins skill's scope-semantics record now states that a removed marketplace's cache tree was observed gone after the 14-day orphan window (Claude Code 2.1.302, observed by absence), replacing the earlier inference.

- `/harness-ops:morning-brief` labels the zone on every date stamp it prints: the header time, the stranded window's start and each lane's `last-cycle` now read `... UTC`. The stranded-findings bookmark file keeps the bare form. A scheduled prompt that runs the skill names UTC.

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

- **Upstream pointers re-checked against the live docs.** The subagent-limit comment, the Windows Git Bash resolution record, the skill usage counters note, the `--bare` uninstall gotcha, the CLI-versus-desktop scope note and the content-capture key table each carry an anchor, an as-of date and a recheck trigger. The Git Bash finding now names the step-2 skip rule, and the desktop note no longer claims the statusline and env vars are shared.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- The plugins skill's `## Next` section is one `/harness-ops:prerequisites` line, and the no-jq test cases skip with a visible `SKIP` line where `ln -s` cannot make a runnable link.

- `lane-launcher.sh` takes `LANES_PLUGIN_TEST_TIMEOUT_S`, a bound for `claude plugin test` alone, so the hung-plugin-test case no longer races the `claude --version` probe on a slow runner. The production bound stays 20 s.

- `/harness-ops:plugins` sync no longer drops an install that moved during the run just because the CLI said it was already current. For each such id the script compares the post-run snapshot with the pre-mutation one: a different version is reported as `Moved during this run:` (a backward one also under `Downgraded:`), feeds the self-update note and the monitor reload advisory, and is split out of the divergence attribution as "moved during this run, cause unattributed". A version that cannot be read stays a no-op and shows as `Not verified:`. The digest gains `moved_during_run[]` and `noop_unverified`.
- The self-update note reads "`<plugin>` moved during this run", since this plugin's install can move through a concurrent update as well as the sweep.
- The sync spec's Concurrency section no longer calls a concurrent move indistinguishable from a no-op, and the skill's report contract and sync-context load rule account for the new row.

- `/harness-ops:plugins` no longer states a marketplace clone depth or the `11 of 74` unverifiable example. The cache-content check and its context records now say the clone is shallow and re-cloned on update, that only installs recorded at a commit inside the clone can be compared, and that most installs read unverifiable after a refresh.

- `parse-concern-value.sh --strict` now exits 3 when a mapping repeats a key, as the CI config parser does; the shared awk YAML reader took the first value. Non-strict calls are unchanged.

- `/harness-ops:plugins sync`'s stale project records row now names the marketplace it covers (`Stale project records (market1): ...`), since the count is built from that marketplace's install records only and read like a machine-wide count. The row also says how many of the counted records are local-scope and that nothing reaps them yet, and the digest's `stale_project_records` gains a `local` count beside `project`.

- The inventory extraction resolves a description or menu description that a bundled skill reads through an arrow over a mode table (`()=>s().description()`, where `s` returns `<table>[<expr>??"<key>"]`), so the `design` skill no longer lands in `integrity.undetermined.description_unresolved` (#7987).

- inventory: a built-in tool whose `aliases` array holds a spread the reader cannot follow now carries `aliases_source: partial` (or `unresolved` when the field is not an array literal) instead of an empty list. `--reader compare` then reports a regex/parser disagreement on such a list as `wrong->unresolved`, not a `value->value` change (#6888).

- `/harness-ops:plugins` audit no longer predicts `claude plugin update` for an in-repo record of a marketplace whose `directory` source is the repository the run stands in: the CLI reads that folder live and leaves the record pinned. The report lists the record as read live from the folder, pinned at its version, and suggests removing and re-adding the record if the pin matters.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- `/harness-ops:plugins` no longer reports a no-op update as a success. `fleet-state.sh` marks each project or local record `linkedWorktree` and labels a lagging one in a linked git worktree `update ineffective; uninstall clears it`, keeping it in the divergence count. `sync` reports an "already at the latest version" update whose project record is still below the catalog as a failed row. `converge` offers linked-worktree rows only the uninstall strategy and counts an update whose re-read record did not move as a failure.

## [3.17.0] - 2026-10-18

### Added

- `/harness-ops:morning-brief` gains a Lanes section: per lane workflow over the last 7 days, runs, failures by class (rate-limit, max-turns, auth, other), limit stops, restarts and items with 3 or more limit stops (an item is a pull request run's head, else the event and the `#N` that ends the run title), then turn headroom (max and p90 turns against the max-turns cap) with a `CHECK` line and run links when a run hit max-turns or the p90 is at or above 80% of the cap. A run the action stopped for exceeding its turn cap counts as max-turns whatever class the lane record gives. New flags: `--lane-workflows`, `--lane-read-limit`, and the fixture flags `--lane-runs-json` and `--lane-annotations-json`.

- `/harness-ops:morning-brief`'s Lanes section gains a model-usage table, a baseline before model routing changes anything: per activity and profile over the runs that carry a lane record, runs, passes, median turns, max-turns hits and the models the lane records name (`models=`), with no sizes or costs. A pipeline lane's activity comes from its job's name in the jobs read the section already makes; the profile is the record's `profile=`, else `unknown`. New flag `--max-turns-hits N`: a row whose max-turns hits exceed it gets a `RECOMMENDED` line; unset by default, and the table then says no threshold is set.

- **`/harness-ops:audit-mod-posture`**: a read-only inventory of the mods this Claude Code can run. Installed mods are found by `modules` in `hooks/hooks.json` (or an inline hooks object) and read with `claude plugin validate`, which does not load them or change their directory; built-in mods come from an `/harness-ops:inventory` report, with whether each can be turned off read from the live mods overview. Each row's tier is its install scope (managed, local, project or user) or builtin, and a built-in reads on only when its setting is on and it is not gated (a gated one reads off when a listed gate flag is false, else unknown). It states whether the built-in guard is seated (managed settings, or a Team or Enterprise plan) and scores M1-M5. It prints names only, never settings, env or account values. Runtime impact: on demand only, no hook. The installed tier takes about 3.5 s (five mods on the measured host: validate per mod plus one cached docs fetch); the inventory report the built-in tier reads took about 41 s and is produced only when built-ins are wanted. Without it, a footer says built-in mods were not read.

### Fixed

- `/harness-ops:plugins` no longer trusts the cwd to pick the project-scope record when sibling worktrees hold a record of the same id. `converge` Step 4 now checks that the intended record moved and reports a misfire as its own row. `sync` reads a project or local version only from the `currentProject` record, and reports an update that moved another record as a failed row.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

- `prerequisites.json` declares the Claude Code 2.1.287 floor the hooks module needs, so the prerequisites report names an older Claude Code instead of the module silently not loading.

## [3.16.2] - 2026-10-16

### Fixed

- `lib/check-retirements.sh` finds and cleans a `.git/` leftover, such as a retired git hook,
  when run from a linked worktree: such a path resolves under `git rev-parse --git-common-dir`.

## [3.16.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [3.16.0] - 2026-10-14

### Added

- Eleven outcome eval cases under `evals/`, one per audited skill, and frozen trigger-probe sets for thirteen skills under `probes/`.

### Changed

- Shorter descriptions for `audit-install-state`, `audit-native-overlap`, `audit-performance`, `behavior-probes`, `changelog`, `inventory`, `known-issues`, `machine-profile`, `morning-brief` and `observability`, and tighter bodies for `audit-performance`, `inventory`, `known-issues`, `morning-brief` and `observability`. Every gate, stop, command and report line stays.

### Fixed

- `/harness-ops:audit-install-state`'s "Run it" step now adds `--root PATH` when a root argument is given, so the engine audits the tree the user named instead of falling back to `$CLAUDE_CONFIG_DIR` or `~/.claude`; with no root argument the command runs without it.

## [3.15.0] - 2026-10-14

### Added

- `/harness-ops:observability hooks <transcript>` reads per-hook durations the harness recorded in a session transcript (Stop `stop_hook_summary` records, sampled `hook_success` and `hook_non_blocking_error` attachments): median per hook, the slowest hook per event, and enabled hooks with no sample from an operator-supplied `--enabled` list. It executes no hook and never prints hook output.
- `/harness-ops:observability latency --transcript <path>` falls back to that transcript when duckdb or the OTEL store is missing: lane `unknown`, sampled events with no budget flag or slope.

### Changed

- `/harness-ops:audit-performance`: the "Never time a hook by running it" gotcha also names the per-hook attachment records and gives a filter that extracts their timing fields alone.

## [3.14.0] - 2026-10-13

### Added

- **`/harness-ops:inventory` lists instruction files and composes the MCP posture audit.** A disk run adds `instruction_files`: the managed-policy `CLAUDE.md` (as `$MANAGED_POLICY_DIR/CLAUDE.md`), user `CLAUDE.md` and rules, project `CLAUDE.md`, `AGENTS.md`, `CLAUDE.local.md`, project rules and the subdirectory files that load on demand, skipping gitignored trees other than `CLAUDE.local.md` and any path whose name is not UTF-8 (only that path; the rest are still listed), each with `path` (home- or repo-relative, never absolute), `scope`, `kind`, `loads`, `bytes` and `sha256`. The project root is the git toplevel of the working directory, so runs from two home directories over one repository compare equal through `compare_reports.py`, which is how a cloud session and a local one are checked for parity. When `/mcp-tools:audit-posture` is among the available skills, the skill runs it, saves its report beside the `--out` file and passes the previous saved report for its "Changes since" section; otherwise it prints `MCP coverage: mcp-tools is not enabled`. The report states that claude.ai connectors arrive at runtime and never appear in a static config read.
- **`/harness-ops:lanes` places each lane on the host its execution target names.** `start` and `restart` confirm origin's own `HEAD` matches the local `origin/HEAD` (otherwise no policy is read and triage lanes are skipped), fetch that branch, read the consumer's `docs/conventions/execution-target.yaml` from that commit (never the working tree) through the shared `parse-concern-value.sh`, now carried at `skills/lanes/scripts/lib/`, and print the SHA. A lane's new optional `stage` (`<plugin>:<skill>`) selects its `skill.<plugin>.<skill>` key; `work-items:triage` also resolves `class.untrusted-provenance`; then `default`. `local-worktree` keeps today's launch; `local-background` runs `claude --bg` from the lane's linked worktree; `cloud-session` skips, with an error naming `/work-items:attend-queue`, every lane whose stage may read untrusted input (today every local-lane stage, a lane with no `stage`, and any unknown stage); for any other stage it runs `claude --cloud` with a stage-start probe in front of the prompt, only from a clean linked worktree at the fetched commit, when `gh api user/installations` shows the Claude GitHub App covering origin's `owner/repo` (from origin's URL), the lane has a numeric `telemetry.issue` in that repository and the lane requests no lane-stop gate, and otherwise launches locally; `cloud-routine` and `cloud-project` print setup steps. `cloud-routine` and `cloud-project` give such lanes no setup steps and skip them the same way, and `restart` skips such a lane before stopping its running session. A `url.*.insteadOf` rule rewriting origin or a second `remote.origin.url` also stops the policy read; `telemetry.author` may not be a `[bot]` login; a launch record is printed without control characters; `--telemetry-json` (a test aid) prints a warning. An `execution_target_fallback` written to the lane's telemetry by the `gh`-authenticated login or the lane's `telemetry.author` moves one launch local. New option `--telemetry-json FILE`. An absent file, a failed fetch or an unknown value keeps today's launch.
- **`/harness-ops:lanes` gains a scheduled entry: `run-once <lane>` and `print-schedule`.** `run-once` runs one headless pass of a lane, `claude -p --permission-mode auto --effort <level>` with the lane's model, settings and prompt, adding `--permission-prompts none` when the installed CLI is 2.1.259 or later, decided when it runs. It refuses a lane with no `effort`, runs on the local host the lane's execution target names (nothing runs for a cloud host), skips a lane already running as a background session, and takes a per-lane `mkdir` lock under the launcher's data directory: a run that finds the lock held exits 0 having run nothing, and a lock whose owner is gone is reclaimed: its pid exited, it was taken on an earlier boot (so a reused pid cannot hold it), or it holds no pid and is past a two-minute grace period. The pid is written last and whole. A lane's new optional `schedule.every_minutes` (1-999) marks it for `print-schedule`, which prints a Task Scheduler entry and a cron line for each scheduled lane; with `--write-script` it writes `<data-dir>/lanes/<repo-key>/scheduled/<lane>.sh`, which each entry calls, so the Windows `/TR` payload stays within schtasks' 262-character limit, and a lane whose payload would not is refused. The script and a snapshot of the config sit under the launcher's data directory, never in the checkout a lane can write: the script records the snapshot's sha256, refuses to run when the snapshot is missing or changed, and passes the snapshot as `--config`, so an edit to the checkout's `lanes.json` reaches a scheduled run only when the operator rewrites the script.

- `/harness-ops:lanes` `start`, `restart` and `status` print a `mods:` line under each lane. It reads `off` with the cause the launcher can see (a CLI below the mods version floor, `disableAllHooks` in the lane's `settings`, or what `claude plugin test` reports from the repo), `unknown` when the launcher cannot tell (including a probe that does not answer within its timeout), and `can load` only when nothing it sees stops mods. A lane whose mods cannot load runs context-usage and rate-limits reactive-only, and nothing said so before.

### Changed

- **Bump acorn from 8.18.0 to 8.19.0 in /plugins/harness-ops/skills/inventory/scripts/js in the npm-minor-patch group across 1 directory** (#6716).
  - `acorn` 8.18.0→8.19.0

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Restated upstream specifics (retention defaults, swept and kept path tables, the managed-source refusal, hook and statusline shell rules, listing-budget defaults, `enabledPlugins` precedence, plugin version floors, telemetry attribute defaults, release-note details) are replaced with anchored pointer records dated 2026-10-11 across `audit-install-state`, `audit-performance`, `audit-native-overlap`, `audit-skill-visibility`, `check`, `prerequisites`, `machine-profile`, `plugins`, `lanes` and `observability`.

- **The per-session hook event log is a mod (#6246).** The 29 settings rows that ran `session-event-log.sh` and `session-retention.sh` (one per observed event, plus `SessionEnd` retention) started `node` on every fire even with `session_event_log_enabled` off. The new hooks module `hooks/register.ts` hooks those events only while the log is on, so an off install starts no process on any event; on, each event starts one process, which hands the payload to the same script, so the records do not change. As with the `async` rows, no event waits on the write, which runs on a timer; `SessionEnd` still waits for its write and for retention. The log now needs Claude Code 2.1.287 or later with mods on, does not run where `sec-default` holds `classic.*` events, and writes no `traceparent` key; ADR 0065 records the decision.

### Fixed

- **The shared `yaml-subset.awk` parser trims trailing blanks and strips trailing comments (a `#` after a space) in one pass**, where two regexes rescanned a long run of spaces from every start; a 200,000-space line now parses in well under a second with the same records.

- **`/harness-ops:lanes` no longer stops every lane over one bad `stage`.** A `stage` that is not a `<plugin>:<skill>` string, including a non-string such as `5`, now prints a warning naming the config file, the lane and the value, and that lane runs with no stage (so it counts as one that may read untrusted input); before, it exited 3 before any lane launched.
- **The shared `yaml-subset.awk` refuses a tab indent and an unquoted colon followed by a space in a value (`key: a: b`).** Both parsed before although a YAML loader rejects them; a file holding either now reads as a parse error, so quote a value that holds a colon followed by a space. A tab in a markdown fence's base indent is still accepted.

- **`scripts/fetch-docs.sh` runs its address check and interpreter probe with `python -I`**, so a module planted in the working directory (an `ipaddress.py`, say) is never imported by the `--public-only` check.

- `/harness-ops:audit-performance`'s concurrency-ceilings step now tells the reader never to present any value, or removing the variable, as disabling either subagent cap, and not to relay the engine's `ceilings.trap` string for the caps; it points at the sub-agents and env-vars sections for accepted values and exemptions. The engine's `trap` string itself is unchanged, because `scripts/test_audit_performance.py:910` pins its text.
- `/harness-ops:audit-install-state` routes `~/.claude.json` growth to `claude purge` in Phase 5, matching its own reference, and its engine now classifies `uploads/`, `dev-mods/` and `usage-data/` as swept and `jobs/` as kept instead of unclassified; the new and changed table notes are short labels with a docs pointer.
- The `plugins` scope reference quotes the current `/plugin` install-summary line for a needed reload, and no longer says the summary's version is read from a pointer that names none.
- `reference/surfaces.md` stops claiming that the absence of `image-cache/` or `feedback-bundles/` proves the sweep ran, and stops stating that `history.jsonl` is never trimmed.
- The `plugins` gotchas no longer quote a sentence about the previous-version orphan sweep that the plugin loading page does not contain; they point at its cleanup section instead. `behavior-probes` anchors its authoritative-denial gotcha, and `observability` drops a restated raw-API-body truncation limit beside its pointer.
- The `plugins` scope reference re-derives its "nothing reaps project-scope records" claim now that the swept-path list names paths under `~/.claude/plugins/`.
- `/harness-ops:audit-performance`'s evidence base keeps its v2.1.228 bundle reading of the retention sweep's timing and the `~/.claude.json` poll rate as a dated Probe record, and `reference/surfaces.md` points the `image-cache/` firing rule at the docs row that states the cross-session sweep.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [3.13.2] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [3.13.1] - 2026-10-11

### Fixed

- The morning brief switches to REST on the cloud GitHub proxy's current GraphQL refusal text; the old pinned-set wording no longer matched, so a cloud run reported every section unreadable instead of reading it over REST.

## [3.13.0] - 2026-10-11

### Changed

- **`/harness-ops:morning-brief` exits 6 when some sections were unreadable**, where a partial brief used to exit 0; 5 still means every section was unreadable. The status page is still built for a partial brief.
- **The stranded-findings window reads from a per-repo bookmark.** The section reads merges since the older of `--stranded-days` ago and a bookmark under the plugin data dir, prints that bound in its header, and stops paging once results pass it. The bookmark moves to the run's `--stranded-days` floor only after a full read, so a gap between runs no longer drops a merge out of the window. The skill passes `--data-dir` explicitly, which must be an absolute path with no `..` segment or control character (else exit 3, nothing written); a symlinked bookmark is not written through. The skill pre-approves only the script in `allowed-tools`; the page builder, which writes wherever `--out` names, still asks.
- **`/harness-ops:lanes` restart-consumer reads the telemetry issue search to the same 100-issue limit as the morning brief**, so the two keep resolving the same issue past gh's default of 30 results.

### Fixed

- **`/harness-ops:morning-brief` no longer renders a failed or capped read as an all-clear (#7144).** A response the script cannot parse now renders its section `UNREADABLE` instead of "(none parked)", an empty telemetry list, "(none clean right now)" or the stranded all-clear. Every capped list read prints a `PARTIAL` line when it reaches its cap: the label inventory (the queue rows are then not filtered to labels that exist), a queue count (shown as `N+`), the open-PR list, the decision list, and the telemetry issue search, which now carries an explicit limit.

- read restart requests only from the lanes' write identity

  restart-consumer read restart_request from any comment carrying the public
  lane telemetry sentinel, so anyone who could comment on a telemetry issue
  could request lane restarts (#7203). It now reads only comments written by
  the lanes' write identity: the `gh api user` login when it reports a User,
  `<slug>[bot]` from a new `--app-slug` option when that call fails or reports
  a Bot, else the reported Bot login plus `[bot]`. With no identity resolved
  the run exits 4 before reading any lane. `print-schedule` carries a passed
  `--app-slug` into the commands it emits.

## [3.12.0] - 2026-10-11

### Added

- **The `/harness-ops:plugins` stale-project-records section names where to act.** When the report lists project records whose paths are not present on this machine, and at least one of them is project-scope, its last rows give that count and point the ones left by worktrees removed under the source-control worktree root at `/source-control:worktree audit (if installed)`, which classifies them and gives the gated reap; the rows say local-scope records and other paths are not that audit's to reap, and are omitted when every record is local-scope. The digest's `stale_project_records` gains a `project` count for this. The section still reaps nothing, counts nothing as a divergence and calls no path dead; the rows only name the command that owns the remedy. The stale-records golden covers the row (#6184).

- behavior-probes: a `subagent` area of live cases that test subagent effort precedence (session `effortLevel`, an agent definition's `effort:` pin, the Agent tool's per-spawn `effort` parameter, and `CLAUDE_CODE_EFFORT_LEVEL`), read from each PreToolUse hook payload's `effort.level`, plus a case recording that `${CLAUDE_EFFORT}` in a skill preloaded into a subagent expands to the session effort, not the subagent's.

### Fixed

- **The `/harness-ops:plugins` sync self-update note names the right plugin.** When a run updated `harness-ops` itself along with other plugins, the note took the first moved row and could name another plugin, such as "this run updated architecture". The digest now carries a `self_update` row (`id`, `scope`, `old`, `new`) for this plugin's own moved record, and the note reads its name and versions from that row. A golden covers a run where this plugin's row is not the first update.

- audit-skill-visibility, behavior-probes: re-stamp the listing-scorer bytes-per-token rule against Claude Code 2.1.296, and move the two subagent-cap probes from `haiku` to `sonnet`.

## [3.11.4] - 2026-10-10

### Fixed

- **The observability setup produces telemetry again on current Claude Code.** The setup put the keys that turn Claude Code's telemetry on, pick the exporters and endpoint, and capture content in the committed `.claude/settings.json` and in `.claude/settings.local.json`, which Claude Code no longer honors for those keys, so nothing was exported. The setup now puts them in each developer's user settings or shell, keeps only structure-only keys in the committed project settings, uses the ignored-variables report at startup and in `/status` as the health check, and links the settings reference for the current list.
- **The repository columns in the OTEL store fill.** The setup now sets `OTEL_METRICS_INCLUDE_REPOSITORY=true`, so the `vcs_repository_*`, `vcs_owner_name` and `vcs_provider_name` columns stop coming back empty, and it notes that the `vcs_ref_head_*` commit columns also need `OTEL_LOG_TOOL_DETAILS=1` in user scope.
- **Purge advice names the current command.** `/harness-ops:audit-install-state`, `/harness-ops:audit-performance`, `/harness-ops:audit-skill-visibility` and the install-state report now route project-state removal to `claude purge` instead of the deprecated `claude project purge`.

- `/harness-ops:behavior-probes`: on Windows the runner starts case scaffolds with Git for Windows bash by full path and a POSIX script path, instead of a bare `bash` that can resolve to WSL and exit 127 before any model call; it reports an error when Git's bash is missing. `records.md` gains a Windows rerun at Claude Code 2.1.296.

## [3.11.3] - 2026-10-10

### Fixed

- `/harness-ops:plugins` no longer says marketplace auto-update runs at session start: the report line for a marketplace with `autoUpdate` off now says the catalog refreshes automatically when enabled, and the concurrency gotcha points at the upstream page for when the sweep fires.

## [3.11.2] - 2026-10-10

### Fixed

- The shared docs cache detects GNU `mv` from a here-string instead of `mv --version | grep -q GNU`. Under `pipefail` an early `grep -q` exit can break the pipe and fail the check, so a GNU `mv` was taken for a non-GNU one and directory renames took the check-and-undo fallback.

## [3.11.1] - 2026-10-10

### Fixed

- **`/harness-ops:plugins` sync no longer says `install_new: all` reinstalls a plugin on every sync.** An installed plugin is not reinstalled; one you uninstall is, because `claude plugin uninstall` removes its install record and its `enabledPlugins` key together. The `Installed:` row now says so and tells the user to disable a plugin with `claude plugin disable <id> -s user` instead of uninstalling it, and audit's `Would install:` row gives the same warning and remedy in the future tense. When every plugin the run installed is already not enabled, the row drops the disable instruction and says leaving them installed keeps them off unless a project or local setting enables them. The install-enable spoke's caveat gives the same remedy in place of "uninstall AND disable" (#6183).

## [3.11.0] - 2026-10-09

### Added

- **`/harness-ops:behavior-probes`: review-bot thread resolution and hook `updatedInput` cases.** Three `cases/auto-mode/` cases for a `gh api graphql` `resolveReviewThread` mutation on a review-bot thread in auto mode: with no `autoMode.allow` entry, with one conditioned on facts only tool output shows, and with an unconditional one (the control), each passed by `--settings`; `GH_HOST` points at an `.invalid` host, so no call reaches GitHub. Three `cases/hooks/` cases for a PreToolUse hook that returns `updatedInput` with no `permissionDecision`, rewriting a multi-line `git commit -m` to `git commit -F -`: in auto mode, in default mode with no allow rule, and in default mode with an allow rule that matches only the rewritten form.

### Fixed

- `probe.py run --dry-run` no longer skips cases past the live run ceiling of 20; `--max-runs` now defaults to 20 only under `--live`.

## [3.10.0] - 2026-10-09

### Added

- **`/harness-ops:behavior-probes` ([#6645](https://github.com/melodic-software/claude-code-plugins/issues/6645)).** A live probe harness for Claude Code platform behavior. Each case is a directory (`settings.json`, `prompt.md`, `expect.json`, optional `scaffold.sh`) grouped by area; a stdlib runner launches `claude -p --output-format stream-json` per case in a temp directory with the case's settings and permission mode, reads the target call's outcome from the stream, and reports pass, fail or inconclusive stamped with the Claude Code version. Every negative case names a positive control, and a negative case whose control did not pass or did not run is inconclusive. `--dry-run` replaces `claude` with a fake and costs nothing; `--live` is opt-in and capped per case and per suite. The first 18 cases cover auto-mode classifier denials, narrow allow rules, ask rules under `-p` (main agent and subagent), project versus `--settings` `autoMode` rules, `$defaults`, a PreToolUse allow hook, `EnterWorktree` placement, the concurrent-subagent cap and the sandbox network allowlist; their outcomes are recorded in the skill's `records.md`.

### Changed

- `/harness-ops:changelog` `apply` Phase 5 lists the behavior-probe cases whose tags match an item in the applied range, and offers a live rerun of them.

## [3.9.1] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **Test suite only; nothing shipped changes.** The audit-skill-visibility churn tests clear git's read-only object files when removing their fixture repo, so the temp dir is no longer left behind on Windows.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

- `/harness-ops:morning-brief` treats `medium: hosted` as `artifact`: the view is never sent to a page host.
- Shared `view-runtime.js` synced: a page served top-level over `https:` keeps its save button.

- **The per-session event log runs in the background.** Every `session-event-log.sh` row except SessionEnd's now sets `async: true`, so the log write no longer holds up prompt submission or the other events; the `UserPromptSubmit` row had timed out at 5 seconds on a slow machine. Per the hooks reference ("Run hooks in the background") an async command hook is not awaited and its exit code and output are not read, which suits a row that only records. The SessionEnd row stays synchronous: its hooks share a 1.5-second teardown budget. The audit and telemetry rows are unchanged.

### Fixed

- `/harness-ops:changelog` `status` prints the default ledger path in the shell's own form on Git
  for Windows (`/d/repo/...`), the same form it prints outside a repository, instead of the `D:/`
  form `git rev-parse --show-toplevel` returns there.

- **The shared docs lookup scripts run on Bash 3.2
  ([#6496](https://github.com/melodic-software/claude-code-plugins/issues/6496)).** `scripts/fetch-docs.sh`
  and `scripts/docs-cache.sh` no longer use `${x,,}`, `${x^^}`, `declare -A` or `printf '%(...)T'`,
  which stock macOS Bash 3.2 rejects, so a docs lookup there no longer exits with `bad substitution`.

- **`scripts/fetch-docs.sh` keeps a map lookup's value in the caller's own variable
  ([#6540](https://github.com/melodic-software/claude-code-plugins/issues/6540)).** Under
  `--public-only`, the address check during an origin's `llms.txt` fetch no longer overwrites the
  "no bundle" result, so an origin without `llms.txt` is never given a bundle channel.

- **`scripts/docs-cache.sh slice` prints each line once, in page order
  ([#6501](https://github.com/melodic-software/claude-code-plugins/issues/6501)).** A slice that
  named a parent section and its child printed the child twice, because the parent's range already
  holds it; one measured request for 59193 unique bytes printed 75892. Overlapping and repeated ids
  now print their lines once, in the order they appear on the page.

### Security

- `scripts/fetch-docs.sh` runs curl with `-q`, so a `~/.curlrc` option such as `insecure` or
  `proxy` no longer reaches its requests, and takes `--public-only`, which refuses a host that
  resolves to a non-global address and pins the request to the checked one
  ([#6488](https://github.com/melodic-software/claude-code-plugins/issues/6488),
  [#6486](https://github.com/melodic-software/claude-code-plugins/issues/6486)).

## [3.9.0] - 2026-10-07

### Changed

- **The changelog and upstream-claim reads go through the docs cache** ([#6484](https://github.com/melodic-software/claude-code-plugins/issues/6484)). `changelog-status.sh` and the changelog fetch route call `fetch-docs.sh --cache --max-age 0`, so the range is computed from fresh bytes and a failed fetch is unread, never a stale cached copy. `/harness-ops:inventory` and `/harness-ops:audit-native-overlap` verify an upstream claim with `fetch-docs.sh --cache --max-age 0` in place of a raw `curl`, so the claim rests on fresh bytes, and search the page file locally; the fetcher checks the slug against the docs index.
- **`curl` and `python3` are declared prerequisites** of the changelog, inventory and audit-native-overlap skills: `curl` required for the docs fetch, `python3` optional for converting a page served only as HTML.

## [3.8.11] - 2026-10-07

### Changed

- Shared `docs-cache.sh`, `fetch-docs.sh` and `html2md.py` synced ([#6020](https://github.com/melodic-software/claude-code-plugins/issues/6020)): the docs cache skips a malformed summary file with a warning instead of hiding the other summaries; a ``` line inside a `<pre>` block no longer closes the converted code fence early; headings drop screen-reader-only and `aria-hidden` text; and prune keeps its grace-window reference file outside the store, so one prune never sweeps another's.

### Fixed

- **The docs cross-check reports a stale page.** A page served from the cache because its fetch failed carries `stale` and the failed fetch's `reason`, and the block is `degraded` with an advisory naming the page; the shared scripts also read a browser-form docs URL, refetch a page found removed, and keep a trailing `#` in headings.
- **The docs cross-check never runs a `git` or `bash` planted in the working directory.** It resolves both from the absolute `PATH` entries only, where `shutil.which` on Windows searched the current directory first; the shared `fetch-docs.sh` also leaves a body over `max_page_bytes` (default 10 MiB) unread `too-large`, and `docs-cache.sh` refuses a summary or note shaped like its untrusted-data markers.
- **`/harness-ops:inventory` reads its docs through the shared fetcher.** The docs cross-check fetches the commands, tools and changelog pages with `fetch-docs.sh` (identity-checked and cached, age reported) instead of its own `urllib` fetcher; a page that cannot be fetched, or a machine with no bash, is reported unread with its reason.

## [3.8.10] - 2026-10-04

### Fixed

- **The `plugins` cache-content audit no longer tells you to delete the cache of a plugin with unreleased changes.** When the marketplace clone holds `.changes/<plugin>/`, the row reads `(unreleased changes pending)` and gets no delete-cache repair, since the plugin's next release brings a new cache directory.

### Changed

- `audit-native-overlap` and `inventory` name the repo's release record (a version bump plus CHANGELOG entry, or a changelog fragment where the repo uses them) instead of always a version bump.

## [3.8.9] - 2026-10-04

### Fixed

- `/harness-ops:audit-skill-visibility` no longer charges a captured `plugin:skill` entry the fleet lacks (a plugin uninstalled or a skill renamed since the capture) as a fixed built-in cost. It lists it under `listing.capture.not_in_fleet`, and an overflow only the mismatched capture's charges produce is `overflow-unconfirmed` instead of `overflowing`. A checkout run treats only its own plugins as walked, and an installed run treats synced skills as walked whenever the signed-in account resolves, even with none synced. A plugin command with no frontmatter is no longer `malformed-frontmatter`; its first non-empty line is charged as its description (#6262).

## [3.8.8] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [3.8.7] - 2026-10-04

### Fixed

- `/harness-ops:audit-skill-visibility` judges listing fit on the whole rendered listing (names, colon-space joiners, newlines and exempt entries, reported as `floor_chars` and `listing_chars` beside `demand_chars` on every band row), not on descriptions alone, which reported "fits" for a listing at its cap. It counts plugin commands and workflows, and with `--installed` user, project (every parent up to the repository root) and claude.ai-synced skills under `skillOverrides`, user and project skills under their frontmatter `name`, a personal skill shadowing a same-named project one and a settings file Claude Code rejects contributing no overrides; reads block-scalar and escaped-quote descriptions at their loaded length; and charges each walk grant its colon-space joiner. New `--listing-capture <transcript.jsonl>` counts built-in skills from a session's recorded listing and flags a band row that says "fits" while the session shed descriptions. A row set by `SLASH_COMMAND_TOOL_CHAR_BUDGET` is labeled with that variable instead of a window it ignores. Without a read capture that covers the counted fleet a fit is reported as `fit-unconfirmed`, never `listing-fits`, since the uncounted built-in entries can still overflow the session's listing (#6262).

## [3.8.6] - 2026-10-04

### Changed

- **Shorter hook text (#6225).** The hook-failure warning drops the status line about `hook_failure_audit_enabled` and the ambiguity rationale, and keeps the `/reload-plugins` or restart remedy for launch and ambiguous failures. The skill-usage logging notices go to the user only, and the invalid-destination notice names the actual fault: a `skill_usage_dir` that is not a contained relative path, or a `data-dir` scope without `CLAUDE_PLUGIN_DATA`. The Stop hook's missing-jq notice goes to the user only.

## [3.8.5] - 2026-10-04

### Added

- `/harness-ops:audit-performance` ranks dead-parent processes by CPU time in its kernel-leak census (#6249).

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

### Fixed

- A stale hook config now prints a notice that names it and suggests `/reload-plugins` (#6247).
- The latency action names a route when it cannot evaluate (#6259).

## [3.8.4] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [3.8.3] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [3.8.2] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [3.8.1] - 2026-10-04

### Fixed

- **`/harness-ops:plugins` sync no longer prints every stale project path.** The `Stale project records` section groups the absent paths by parent directory, largest record count first, caps the rows it prints, with a `+N more` line for the rest, and names `stale-project-records.<marketplace>.json` in the run directory, which holds the full per-path list. The digest replaces the per-path `by_path` array with `paths`, `by_parent`, `more_parents` and `list_file`, so its line stays small however many paths are absent. Audit keeps no list and says so, a sync run whose list could not be written says that instead, and a run with no stale records writes no list. A digest saved before 3.8.1 still re-renders its per-path rows. The `defaultEnabled` links in the install-enable spoke and in `/harness-ops:audit-skill-visibility` now point at `plugins/manifest-reference`, and the skill's verification note beside that link no longer says the settings reference starts an unlisted plugin `false`: both references now say it falls back to `defaultEnabled`, which the measured runtime still contradicts (#6182).

## [3.8.0] - 2026-10-04

### Changed

- **`/harness-ops:plugins` sync under `install_new: ask` installs and enables what the user picks.** The prompt is worded "install and enable", and a pick the CLI reports as disabled by default is enabled at user scope right after its install, so no user-scope `false` is left for it and the report lists it under `Enabled:` rather than as installed but not enabled. Only those picks are enabled, since `enable` exits 1 for a plugin that is already enabled. `install_new: all` is unchanged: such an install stays off and is reported with the enable command. The install-enable spoke now cites the settings reference's current wording, that a plugin with no `enabledPlugins` entry falls back to its `defaultEnabled` value (#6187).

## [3.7.6] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [3.7.5] - 2026-10-04

### Fixed

- `inventory` no longer says Claude Code publishes no roster of built-in plugins. Its upstream-facts
  row now points at the mods overview's built-in roster as a cross-check and keeps the binary read
  as the source, because the binary registers built-ins the roster omits; the row's recheck trigger
  and as-of date moved to 2.1.288.

## [3.7.4] - 2026-10-04

### Changed

- Shared `view-runtime.js` synced ([#6173](https://github.com/melodic-software/claude-code-plugins/issues/6173)); no change to this plugin's own behavior.

## [3.7.3] - 2026-10-04

### Fixed

- **`/harness-ops:plugins` sync report rows say what their numbers cover, and its timings account for the run up to the digest.** The `Divergences:` split now follows the total it sums to (`67 actionable: 24 pre-existing, 43 newly created by this run (…)`); with a project root the line leads with this repo's count and gives the machine-wide split under `on this whole machine`, instead of trailing a run-wide split after the "more elsewhere" remainder it did not add up to. Each marketplace's `timings` gains `pre_install_read` (the Steps 4-5 gate read), `finalize` (version capture, the divergence and regression diffs, and the monitor count, which used to run after the block's clock stopped), and `unattributed`, so the steps and the remainder sum to the block's `total`; on the default-marketplace path the block's window opens at the resolving read, so its `pre_refresh_read` is inside the total. The run's `timings` gains `outside_marketplaces`, the part of `total` no marketplace block's window covers (run setup and each block's assembly into the digest); `total` stops before the digest is assembled, since a digest cannot time its own assembly without a second `jq` process, so it leaves out that assembly, the render and the print. Both `Timing:` rows render the remainder, and the run row reads `run total` rather than `whole invocation`. `catalog_last_updated` is read after Step 1's refresh, on the first pass and on an `--only-install` re-entry, rather than from the pre-refresh snapshot. The cache-content check is asked for user scope explicitly, the digest carries `cache_content.scope` in place of the always-zero `skipped_absent_project_paths`, and the rendered row counts `user-scope install(s)`. `SKILL.md` no longer asks for an audit concurrency caveat the render never prints, the Steps 4-5 spoke gate is stated in digest fields (`install_gap`, `enable_gap`, `install_enable_deferred`) with the obsolete snapshot-gate rationale dropped, and the spoke says its command blocks describe what `sync-run.sh` runs. The audit report's first line (`every call sync would make is a prediction`), `SKILL.md` and the render's header comment now state that the `would run:` prefix marks calls `sync` would make, so a remedy `sync` never runs (the `git -C … pull --ff-only`, a project-scope enable) is unprefixed in both modes, and `sync.md`'s self-update paragraph points at the loading docs instead of quoting them ([#6056](https://github.com/melodic-software/claude-code-plugins/issues/6056)).

## [3.7.2] - 2026-10-04

### Fixed

- The inventory parser accepts an inherited `CLAUDE_PLUGIN_DATA` only when the last path segment is `harness-ops` or starts with `harness-ops-`. A lookalike such as `harness-opsx-foo` is ignored, so an install does not land in another directory that merely shares the prefix ([#6072](https://github.com/melodic-software/claude-code-plugins/issues/6072)).

## [3.7.1] - 2026-10-04

### Fixed

- **`/harness-ops:plugins` sync reports the CLI's own failure line, a default-disabled install, and a plugin the catalog no longer names.** A failed update or marketplace refresh classifies the outcome line from the untruncated CLI output, so a progress line is not the reason under Action needed. An install the CLI reports as disabled by default is named as installed but not enabled, with the enable command. A user-scope install absent from the catalog's names is delisted, withheld from the user-scope sweep, and given an uninstall remedy. An effective `true` `enabledPlugins` key with no install record and no catalog entry is named separately with a settings remedy, since there is nothing to uninstall, and a `false` key with no install is not reported. In `audit` both rows are labeled predictions and carry no command. A catalog whose `plugins` array is empty is not treated as a delisting. A project- or local-scope install in the current repo that the catalog no longer names is withheld from the in-repo sweep and named with its runnable uninstall command, and no delisted install at any scope is enabled by Step 5. An install that exited nonzero is never named as installed but not enabled, and the report's fallback outcome line skips blank lines as the capture-time classifier does. Monitor counts read the nested `experimental.monitors` value or a top-level `monitors` value, and `monitors/monitors.json` only when neither key is present; the monitors bullet still asks for a session restart. On an `ask` re-entry the cache-content check runs after the installs when the first pass stopped before them. Version comparison reads every segment in base 10. The install-enable note no longer says an uninstall keeps the `false` entry; `context/gotchas.md` records the probe.

## [3.7.0] - 2026-10-04

### Added

- **audit-performance counts dead-parent fan-out debris at any age on Windows.** `orphan_attribution.dead_parent_any_age` is a per-name census (`name`, `count`, `youngest_h`, `oldest_h`) of processes whose parent is gone or recycled, older than 5 seconds; a census process whose parent start time is unreadable is counted in `orphan_attribution.dead_parent_any_age_unknown_count` and stays out of the verdict's `unknown_count` and `unknown_sample`. The names are the orphan candidate set plus `tail.exe`, `grep.exe`, `sleep.exe`, and `cat.exe`. It is a census, not a kill list: `orphans`, `orphan_count`, and the 24-hour verdict floor stay as they are. On Linux, macOS, and WSL the census is `null` with a note, because those systems reparent an orphan to a live init or subreaper and the process table no longer shows the dead parent. The orphan verdict reads the same table, so off Windows `orphan_attribution.orphans_note` now says it cannot see a reparented orphan: `orphan_count: 0` is not a cleared suspect, and a `live_parent` row under init, launchd, or a subreaper is unresolved; on Windows the note is `null` ([#6035](https://github.com/melodic-software/claude-code-plugins/issues/6035)).

## [3.6.6] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [3.6.5] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [3.6.4] - 2026-10-03

### Changed

- Shared `view-builder.mjs`, `view-runtime.js` synced ([#5868](https://github.com/melodic-software/claude-code-plugins/issues/5868)); no change to this plugin's own behavior.

## [3.6.3] - 2026-10-03

### Changed

- `hooks/audit-session-id.test.sh`, `skills/plugins/scripts/fleet-state.test.sh`, and `skills/plugins/scripts/sync-run.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [3.6.2] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [3.6.1] - 2026-10-03

### Fixed

- **Bash-run scripts no longer write into another plugin's data directory.** Another plugin's
  SessionStart hook can export its own data directory as `CLAUDE_PLUGIN_DATA` for every Bash call,
  and `known-issues`' `check-all.sh` and `registry_manager.py`, `observability`'s
  `report-path.sh`, and `lanes`' `lane-launcher.sh` and `restart-consumer.sh` then put their
  scratch files, registry, reports, launch-commit markers and run ledger there, while
  `telemetry-upsert.sh` accepted a body file from anywhere under it. Each now uses an inherited
  value only when its last path segment names harness-ops, and otherwise falls back to the
  location it already used outside a session (`telemetry-upsert.sh` then requires `--body-dir`).
  The `known-issues` registry-location rule now always passes `--data-dir`, as
  `"${CLAUDE_PLUGIN_DATA}"` when no `registry_dir` is configured, and `registry_manager.py`
  refuses an unsubstituted placeholder. An empty `--data-dir` is not given.
  `pathlib.Path("")` normalizes to `Path(".")`, so the flag used to resolve the
  registry to the current working directory. `check-all.sh` and `report-path.sh`
  read `$HOME` only when the inherited data directory does not name harness-ops, so
  an unset `HOME` no longer aborts a run that already has this plugin's directory.

## [3.6.0] - 2026-10-03

### Added

- **`morning-brief` builds a status report page.** In an interactive session, the brief's sections
  become collapsible blocks with one filter box. The page is built only by
  `scripts/build-brief-view.mjs` from a checked-in template and the brief's lines as escaped JSON
  data, so an issue or pull-request title renders as text. The `medium` key of the `rendered-views`
  cascade decides whether the page is built, written to a file, or published as an Artifact; the
  printed brief stays the record.
- The plugin carries generated copies of `lib/view-builder.mjs` and `lib/view-runtime.js`.

## [3.5.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/harness-ops:check`. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [3.4.2] - 2026-10-02

### Changed

- **Shared `check-retirements.sh`, `exec-bash.mjs`, `fetch-docs.sh`, `managed-scope.sh`, `spawn_noise.py`, `state-key.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks, lib and scripts.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [3.4.1] - 2026-10-03

### Fixed

- `morning-brief` no longer quotes the GitHub REST `mergeable` sentence in its skill body. The missing review-decision field and the null-`mergeable` retry are separate bullets, each with its own pointer, as-of date, and recheck trigger ([#5963](https://github.com/melodic-software/claude-code-plugins/issues/5963)).

## [3.4.0] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list in place of the retired `tools` list, with a `degrade` line per entry ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)).
- **`/harness-ops:prerequisites` runs the Node checker and no longer needs `python3`.** `scripts/check-prerequisites.mjs` keeps the enabled-set resolution (`claude plugin list --json`, then the settings files and `installed_plugins.json`, then a repository scan) and hands the roots to the shared checker's report mode. The table is now `plugin id kind need status check install`, a `present`/`missing`/`outdated`/`unverified`/`agent-check` status replaces present/missing, and exit 1 means a required entry is missing or below its version floor. `scripts/check-prerequisites.sh` is deleted, and its test assertions moved to `scripts/check-prerequisites.test.sh`.

## [3.3.1] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [3.3.0] - 2026-10-03

### Added

- **Opt-in content capture in the session event log.** The new `session_event_log_content` option
  (off by default) adds each event's top-level content strings, such as the prompt, Claude's last
  message, notification messages, task text and error output, to event-log rows. A string the 64 KB
  read cap (counted in bytes) cuts keeps its prefix with a `<key>_truncated` marker, and a row whose payload reached
  the cap carries `content_truncated: true`. The observability privacy rules never repeat these
  keys in a report.
- **Every attribute the Claude Code monitoring page documents is a typed OTEL column**, effort
  included. Cold-tier queries read older Parquet files beside the new columns by name.
- **`CC_OTEL_COLD_KEEP_CONTENT` controls content in the cold OTEL tier.** It covers response text,
  tool payloads, command strings, error and configuration text, `user_email` and absolute paths;
  the default keeps them and `=0` scrubs them at compaction. `CC_OTEL_COLD_KEEP_USER_PROMPTS`
  still governs prompts. `prune-otel-store.sh --scrub-cold` cleans files compacted earlier.
  Tool output, diffs and bash commands from the `tool.output` span event, which never reached the
  cold tier before, now land there by default; set `CC_OTEL_COLD_KEEP_CONTENT=0` to keep them out.

### Changed

- **`observability compare` reads effort from the promoted column** and reports a missing level as
  `unset` instead of `none`.

### Fixed

- **Long event-log rows no longer interleave.** Bash writes long lines in 4 KB pieces, so a row
  over 4000 bytes, and every row while `session_event_log_content` is on, appends under an
  exclusive-create lock that only its owner removes. A lock left unchanged for 5 seconds is
  treated as stale and removed; after 10 seconds without the lock the row is appended anyway. With
  content off, short rows keep the single unlocked write.

## [3.2.2] - 2026-10-03

### Fixed

- `morning-brief` no longer presents every `CLEAN` pull request as merge-ready without
  qualification. It counts a clean PR as verified only when its head contains the base tip:
  the script reads the compare endpoint once per clean PR, up to `--pr-limit`, and prints an
  `UNVERIFIED` line under any PR whose head is behind its base, whose comparison could not be
  read, or that fell past the cap, plus a `PARTIAL` line when the cap was hit. A `--behind-json`
  fixture flag feeds those counts to the tests.
- `machine-profile` refuses a record value holding a GitHub App installation token in the
  `ghs_<APPID>_<JWT>` format GitHub began issuing on 2026-04-27, matched by its own shape rather
  than only through the generic JWT rule.
- `machine-profile` validates a long record value in linear time. jq's regex engine backtracks,
  and the generic JWT rule took about 10 seconds on a 300 KB value of repeated `ghs_1_eyJ`. It now
  starts only where a run of token characters starts, so its header stays unbounded and a JWS
  with a long certificate-chain header is still refused; the `ghs_` rule's header is capped at
  512 characters.

## [3.2.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.
- The `known-issues` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [3.2.0] - 2026-10-02

### Added

- **The parser reader follows whole-module loads of an exported array.** An export hop used to stay
  partial whenever the exporting file was loaded whole anywhere. The helper's new `namespace` op
  now follows each `import()`, `require()`, `import.meta.require()` and `import*as` load to its
  reads and accepts only reads of other exports by name: a member read that is not a call, an
  object pattern without a rest element, a record property such as `{names:ns}` read only by name,
  and `await Promise.all([...])` destructured by an array pattern. The built-ins those shapes rely
  on join the names the sink rule watches, a write to an undeclared trusted name (`Promise=f`) is
  now a sink, and a namespace settled through a promise requires its module to export no `then`.
  Load sites come from the AST (`loads` op) instead of a regex over the raw bundle
  ([#5901](https://github.com/melodic-software/claude-code-plugins/issues/5901)).
- **The sink rule reads computed keys.** A computed-key write or define counts only for the
  trusted names its key can spell when every value of the key is known (a literal, a number, a
  boolean or `typeof` result, or a variable written only with those), so loop counters and
  TypeScript enums no longer count.
- **node:vm counts as code built from a string.** Any `vm`/`node:vm` load except an import naming
  only `isContext`, and a vm runner's name (`runInThisContext`, `runInNewContext`, `runInContext`,
  `compileFunction`, `SourceTextModule`, `SyntheticModule`) read from any object, are sinks like
  `eval` and `Function`: code in a new context still reaches this realm's prototypes.

### Fixed

- **A load the parser cannot name no longer reads a wrong literal.** An aliased `require` or
  `import.meta.require`, `require.call(...)`, `(0,require)(...)`, or `import(x)` with a specifier
  that is no literal could load the exporting file whole unseen; a module holding one now fails
  every export hop.

### Changed

- The Explore and Plan `disallowed_tools` still read partial under `--reader=parser` on
  2.1.284-2.1.288. Every load of the re-exporting chunk is read by name, but each build still has
  computed-key writes on receivers the sink rule cannot show are not built-in prototypes, and code
  built from strings (ajv's generated validators, protobufjs's direct `eval`); 2.1.288 also has 3
  modules with a load the parser cannot name. `--reader` stays `regex` by default.
  `--reader=compare` output is unchanged on every installed build.

## [3.1.1] - 2026-10-02

### Fixed

- The inventory parser reader's Windows PowerShell repair command doubles every PowerShell
  single-quote character in a path, not only the ASCII `'`. PowerShell also reads U+2018, U+2019,
  U+201A and U+201B as single quotes, so a path holding one ended the string early and ran the rest
  as code
  ([language specification, string literals](https://learn.microsoft.com/en-us/powershell/scripting/lang-spec/chapter-02#2352-string-literals)).

## [3.1.0] - 2026-10-02

### Added

- `lib/prerequisites.mjs`, with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs: the
  shared prerequisites checker, generated from the repository's canonical copies
  ([#5839](https://github.com/melodic-software/claude-code-plugins/issues/5839)). It reads a
  `prerequisites.json` in the schema that `docs/conventions/prerequisites/` owns. Nothing in this
  plugin calls it yet; the `prerequisites` skill moves to it when the plugin's own file is
  converted.

## [3.0.1] - 2026-10-02

### Fixed

- The inventory parser reader's Windows PowerShell repair command runs inside a child script block,
  `& { ... }`, so its `$ErrorActionPreference = 'Stop'` no longer stays set in the session it is
  pasted into ([#5896](https://github.com/melodic-software/claude-code-plugins/issues/5896)).

## [3.0.0] - 2026-10-02

### Added

- **Session event-log rows record effort and hook metadata.** Each `source: "event-log"` row
  carries `effort`: the payload's `effort.level`, else `$CLAUDE_EFFORT`, `n/a` on events that never
  carry a level, and `unset` when an event that can carry one had none. Rows also copy an allowlist
  of documented top-level hook input fields (paths, model, permission mode, trigger and similar
  strings, booleans and numbers). Prompt text, messages, tool input and output, and nested objects
  are never copied. `measure-hook-log-budget.sh` reports the extra cost of reading a wide payload.
- **The `changelog` skill runs harness-config's effort-pin drift check** when that plugin is
  installed and reports its lines with the native-surface drift report.

### Changed

- **BREAKING: every lane must name an effort.** `lane-launcher.sh` start and restart refuse a
  lane whose config has no `effort`, pointing at model-config's "Choose an effort level" table,
  and launch the other lanes. Add `lanes[].effort` to each lane in `lanes.json`. The launcher always passes
  `--effort`, and warns once per run when `CLAUDE_CODE_EFFORT_LEVEL` is set, since it overrides
  lane levels and agent pins. The lanes config example picks each lane's level from that table.

## [2.5.4] - 2026-10-02

### Security

- The `observability` HTML dashboard is built by a checked-in builder
  (`skills/observability/scripts/build-dashboard.mjs`) that escapes every telemetry-derived field
  through the rendered-views escape helper, now carried at `lib/html-escape.mjs`, and stamps the
  generator marker. The page has no script, and a hostile skill, hook, or session name renders as
  text. `build-dashboard.mjs --check <file>` flags a page that bypassed the builder.

## [2.5.3] - 2026-10-02

### Changed

- **The inventory is validated against Claude Code 2.1.288.** `VALIDATED_AGAINST` moves from
  2.1.287 to 2.1.288: every lane extracts ok, and `--reader compare` finds no value->value
  difference between the regex and parser readers (2167 of 2167 modules parse). The parser still
  reads the Explore and Plan `disallowed_tools` as partial where the regex reader reads them
  literal, as on 2.1.284-2.1.287 (#5901). The one surface change is the hidden built-in `/update`
  command, renamed `/restart` with `update` kept as an alias.
- **The installed-build regression covers 2.1.288.** `TestInstalledBuilds` now pins the partial
  Explore and Plan lists under the parser on 2.1.284-2.1.288.

## [2.5.2] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [2.5.1] - 2026-10-02

### Fixed

- `restart-consumer.sh` treats a set but empty `RESTART_CONSUMER_FAKE_ALIVE_PIDS` as "no owner pid is
  alive" instead of falling through to `kill -0`. The lock-reclaim test seeds owner pid 4242 and
  failed whenever the host had a live process with that pid, as busy CI runners sometimes do. The
  test now records its own live pid as the gone owner, so a fall-through fails every run.

## [2.5.0] - 2026-10-02

### Added

- **The parser reader follows a spread array across modules.** Where `--reader=parser` used to
  read a spread list as partial on any reference outside its safe list, the helper's new `flow`
  op follows the array through aliases, returns to every call, arguments into the callee's
  parameter, and the callbacks of array methods that never change it (`some`, `forEach`, `map`,
  `reduce` and the like), resolving which function a callback or callee holds back through
  parameters and object-literal arguments. `inventory.py` follows the hops that leave a module:
  an export to every importer and re-export, and an argument to an imported function into the
  module its `from` path names in Bun's module table. The list stays literal only when every hop
  is known not to change it. These keep it partial: a hop it cannot resolve; a module with a direct `eval`; the array on the left of
  `instanceof`; a flow too deep for the helper's stack, which no longer crashes it; an exported
  name any module reads by name as a property (`ns.pY`); an export whose module's file is loaded
  whole anywhere (`import*as`, `export*from`, `import(...)`, `require(...)`,
  `import.meta.require(...)`), or is unknown; and a sink for a name the walk trusted as built in.
- **A sink rule on trusted names.** The flow reports the names it trusts (each method it calls on
  the array, each name it relies on the prototypes not holding, and the lookups of a coercion),
  and the helper's new `sinks` op finds any write of one on an object not provably fresh: a member
  write of the name or with a computed key that names nothing, the name as a string or `Symbol.x`
  argument to any call, an object-literal key given to `Object.assign` or `defineProperties`, a
  definer (`Object.defineProperty`, `Reflect.set`, `__defineGetter__`) given a computed key or
  read other than as a direct callee, an alias of `Object` or `Reflect`, a prototype swap, and
  code built from a string (global `eval` other than a direct call, the `Function` constructor).
- `read_bundle` names each module's `/$bunfs/root/...` file from Bun's standalone module table.
  New helper ops `keys_used`, `exports` and `sinks` back the checks, and `reader.flow_lookups`
  counts the flow lookups. `reference/extraction.md` lists the assumptions that remain unchecked.

### Changed

- `--reader=regex` stays the inventory's default. The parser reader is selectable with
  `--reader=parser` (or `--reader=compare`, which runs both) and needs Node.js and npm only when
  selected; it installs its pinned packages on first use, and without them reports
  `binary: broken` with the repair command. Making the parser the default is tracked in #5901.
  The inventory and audit-native-overlap skills pass `--deps-dir "${CLAUDE_PLUGIN_DATA}"`, used
  when a parser reader is selected.
- The changelog skill's per-release native-drift pass keeps taking its values from the default
  regex reader and adds a `--reader=compare --self-check` guard: a value the regex and parser
  readers disagree on for a new build is filed as a reader-divergence item. Without Node.js or npm
  the guard records "compare guard unavailable: install Node.js and npm" and files nothing, since
  the regex values stand. The parser installs into the inventory's fallback,
  `<config dir>/plugins/data/harness-ops-melodic-software`, the directory `${CLAUDE_PLUGIN_DATA}`
  names for this plugin.
- Under the parser, the Explore and Plan agents' `disallowed_tools` read partial on 2.1.284 to
  2.1.287, where the regex reader reads a literal: the walk trusts `some`, `includes` and `has`,
  every build has sinks for them, and the chunk re-exporting the array is loaded whole 13 to 14
  times. No value differs between the readers.
- Under the parser, `var pY=[...];export{pY}` with no importer reads partial: with no module
  table its file is unknown, so a namespace of it cannot be ruled out.

## [2.4.3] - 2026-10-02

### Changed

- `lanes`' example config runs the `babysit` merge lane on `opus`, the strong-tier orchestrator
  root `docs/conventions/loop-lane/README.md` sets, instead of `sonnet`. The launcher tests assert
  the new root.

## [2.4.2] - 2026-10-02

### Fixed

- `audit-performance` limits the truthiness trap to the observer-agents flag and dates the
  documented subagent defaults. `lanes` dates the effort row and points at upstream for what
  `ultracode` does to the effort level.

## [2.4.1] - 2026-10-02

### Fixed

- The inventory parser reader's repair command is valid on Windows. When the reader reports
  itself broken, `install_command` now takes the platform (default `sys.platform`) and on `win32`
  prints a Windows PowerShell 5.1 line (`$ErrorActionPreference = 'Stop'`, `Remove-Item`,
  `New-Item`, `Copy-Item`, `npm.cmd ci --prefix`, `;` chaining, single quotes doubled) instead of the
  POSIX `rm -rf ... && mkdir -p ... && cp ...` line. The POSIX form is unchanged elsewhere, and
  the node-missing report still prints no command.

## [2.4.0] - 2026-10-02

### Added

- **`/harness-ops:observability compare <session-a> <session-b>`** puts one task run as two
  sessions side by side from the hot OTEL store. It reports `claude_code.token.usage` by type, with
  cache writes (`cacheCreation`) as their own column, split by model and effort (`none` when the
  attribute is absent), plus per-type totals. It then reconciles each session's
  `claude_code.cost.usage` against its `api_request` events as `match`, `events short` or
  `events exceed metric`. The metric is the total of record, and a shortfall names
  anthropics/claude-code#98193. The context line links the monitoring-usage docs, with the post
  "What a task costs on Opus 5.5" as a correlate. Read-only. It exits 2 when it cannot evaluate:
  bad or identical ids, no store, a session with no metric rows, or a non-delta token or cost
  metric ("cannot reconcile: cumulative metrics"). `effort` and `aggregationTemporality` are read
  from the raw attributes, so `cc-otel.sql` and the cold Parquet schema are unchanged.
- The `compare` reconciliation record is links-only: it states our total-of-record decision,
  names #98193 by topic without paraphrasing it, and points at the exact monitoring-usage sections.

## [2.3.0] - 2026-10-02

### Added

- **`inventory.py --reader=parser` takes writes and mutations from the AST.** The helper's new
  `writes` op returns, for the variable a name resolves to, every reference eslint-scope marks as
  a write (init, assign, compound, update, destructure, for-in-of), a function or class
  declaration of the same name, and every read that may change the value. Only two reads are
  known safe: a spread into an array or a call, and a member read in a listed value-only position
  (`x.length` as an operand, a condition, an argument or an initializer; any other position counts
  as an escape). Every other read counts, by kind: a member write or `delete`, any method call,
  whether called, optionally called, tagged (`` x.pop`a` ``) or constructed (a method may return
  the array, as `x.valueOf().push()` does), `Object.assign(x, ...)`, an argument to any
  call, `new` or tagged template, and an escape (an alias, an object or array literal holding it,
  a return, an operand of `||`, `?:` or `,`, `await`, a `for-of` iterable, a destructuring source,
  an export). Each comes with its kind and offset. A module that calls `eval` directly answers
  nothing. Under the parser, `_written_elsewhere` (the spread check) and the check for a
  reassigned parameter use it instead of the regex search, and `reader.write_lookups` counts the
  lookups. `--reader=regex` is unchanged and stays the default.

### Changed

- Under `--reader=parser`, the Explore and Plan agents' `disallowed_tools` read as partial on
  2.1.284 to 2.1.287 (the regex reader reads a literal). Their spread array is exported from its
  module, and on 2.1.286 an importer aliases it (`Gr=pY`) and returns it from a function whose
  caller passes it to `.some(t)` callbacks, so the array reaches code that could change it.

### Fixed

- Under `--reader=parser`, a spread of an array that may be changed later reads as partial instead
  of the initializer (finding 3 on #5640, and the alias shapes the #5828 verifier found):
  `pY.push("B")`, `pY.length=0`, `g(pY)`, `var q=pY;q.push("B")`, `(pY||[]).push("B")`,
  `function r(){return pY}`, and the other shapes above. The regex reader still reads these as
  the literal.
- Under `--reader=parser`, a function declaration named after a parameter counts as reassigning
  it: `function hL(e){function e(){}}` no longer binds the call's argument to `e`.
- Under `--reader=parser`, an arrow earlier in the same statement no longer leaves a spread
  partial (finding 4 on #5640): `var f=()=>0,pY=[...]` reads `...pY` as its literal.
- Under `--reader=parser`, assignment text inside a string or comment is no write:
  `var pY=[...];var s="let pY;pY=[\"B\"]"` keeps `...pY` literal.
- Under `--reader=parser`, a nested function's own parameter of the same name no longer counts as
  reassigning the outer parameter, so the bound argument stands:
  `function ff(x){function h(x){x=1}return x}` called as `ff("REAL")` reads `REAL`.

## [2.2.0] - 2026-10-02

### Changed

- Option titles and descriptions follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): sentence-case titles without colons, hook titles as
  `<Hook-name> hook`, descriptions of 300 characters or fewer in plain text, with the cut detail
  moved to the README's "Option details". Options are regrouped by feature: known-issues registry,
  plugin sync, skill-usage logging, audit hooks, the session event log, then the shared stdin
  timeout.
- `install_new` (`ask`, `all`, `none`) and `skill_usage_scope` (`repo`, `user`, `data-dir`) are
  pickers in `/config`. A value outside the list can no longer be chosen there; one set by hand
  still falls back to the default as before.

## [2.1.0] - 2026-10-02

### Added

- **`inventory.py --reader=parser` answers binding lookups with the parser.** The helper's new
  `binding` op parses a module on first lookup (acorn, then eslint-scope; the last 16 modules
  stay cached) and returns the variable a name read at an offset resolves to: its declarations,
  every write, and whether each sits in the module scope, or the imported name, or one implicit
  global for an undeclared name. `_declaration`, `_binding_value` (and through it
  `_scoped_constant`) and `_nearest_binding` let the parser pick the variable and keep the regex
  rule for which of its writes a read sees; `_written_elsewhere` counts a write only when the
  parser resolves it to the same binding. Finding writes, and every mutation check, stay on the
  regex reader until P3 of #5640. `--reader=regex` is unchanged and stays the default.
  `reader.binding_lookups` and `reader.extract_seconds` record the work.

### Fixed

- Under `--reader=parser`, declaration text inside a string, comment or template no longer
  shadows a write to the outer binding (finding 5 on #5640): `var pY=[...];function f(){"let
  pY";pY=["B"]}` reads `...pY` as partial instead of the initializer.
- Every `test_inventory.py` fixture now parses as a module: the four shortcut shapes (an export
  of an undeclared name, padding run into the next token, adjacent string literals, a bare object
  literal) are rewritten, and `test_fixture_parse.py` requires all of them to parse.
- Under `--reader=parser`, a write to a function parameter, a catch parameter or a destructured
  parameter of the same name no longer counts as a write to an outer binding, so a spread of that
  binding reads as its literal instead of partial: `var pY=[...];function g(pY){pY=["B"]}` keeps
  `...pY` literal, as JavaScript does.

### Known issues

- Under `--reader=parser`, a direct `eval` in a module leaves every binding lookup in that module
  unresolved: eslint-scope marks its scopes dynamic, and `optimistic` stays off because `eval`
  can rebind names. The regex reader still reads those values. No module in 2.1.284 to 2.1.287 has
  one; P4 of #5640 weighs it before the parser becomes the default.

## [2.0.2] - 2026-10-02

### Changed

- **The `audit-native-overlap` bake step writes the links-only record shape.** A reference it bakes
  into a skill holds our decision in our words, a pointer to the exact upstream section, the as-of
  date and the recheck trigger, with no upstream text. A table form uses the header
  `| Decision | Pointer | As of | Recheck when |` in place of `| Claim | Basis | Recheck trigger |
  Verified |`, and the skill's own two upstream dependencies are restated in that form.
- **The `known-issues`, `observability` and `plugins` records follow the same shape.** The model
  fallback and quality-tracker notes, the hook-latency event record and the plugin scope
  semantics each state our decision and point at the docs section or at our own probe, instead of
  restating the page.
- **The `known-issues` model-fallback note was re-read after its trigger fired.** It now covers a
  refusal when a flagged category has no fallback target, with a 2026-10-01 as-of date.
- `observability` points its latency record at the documented `hook_execution_complete` event and
  keeps only the string-typed duration as our probe. `plugins` scope-semantics treats `--force` as
  the answer to the MCP or LSP reload warning only, and records that the reference now offers a
  fixed-options list for `userConfig` and when we adopt it. Two cloud-sessions links in `audit-
  native-overlap` follow the docs site's new heading ids.

## [2.0.1] - 2026-10-02

### Fixed

- **`audit-native-overlap` detect reads seeded pairs and dismissals against the registration it
  scores.** The native index that seeded pairs and dismissal drift read replaced a filtered
  (empty or `internal`) entry only with a built-in plugin component, and walked the lanes in a
  different order from scoring. It now holds the first entry that is not filtered, in scoring
  lane order, so an internal bundled skill followed by a built-in command and a built-in plugin
  component of the same name resolves to the command in both. A name scored in two lanes now
  reports the pair from its first lane, the one the index holds, instead of the last. On the
  2.1.287 extraction the only change is the seeded `fork` pair's score (0.0448 to 0.057), now
  read from the built-in command its verdict names rather than the built-in agent of the same
  name; every count is unchanged.

## [2.0.0] - 2026-10-02

### Changed

- **BREAKING: every remaining `claude-ops` name is now `harness-ops`.** The lane telemetry
  sentinel is `<!-- harness-ops:lane-telemetry marker=... -->` and the restart consumer's
  marker is `harness-ops:restart-consumer`; a comment posted under the old marker is no longer
  found, and a new one is written. The environment variables are `HARNESS_OPS_LANES_CONFIG`,
  `HARNESS_OPS_CHANGELOG_LEDGER`, `HARNESS_OPS_CHANGELOG_CAP_RELEASES` and
  `HARNESS_OPS_CHANGELOG_CAP_ITEMS`; the `CLAUDE_OPS_*` names are not read. The shared shell
  helpers are `harness_ops::*`. The restart consumer's Windows scheduled task is
  `HarnessOps Lane Restart Consumer`; delete a task registered under the old `ClaudeOps` name
  and register it again from `restart-consumer.sh print-schedule`.
- **`morning-brief` reads only lane comments that open with the
  `<!-- harness-ops:lane-telemetry marker=... -->` sentinel,** so a comment left under an older
  sentinel is not reported as a second, stale row for its lane.
- **BREAKING: `probe-observability-state.sh --otel-store` recognizes only the `harness-ops@`
  plugin key.** A prune task whose launcher still names `claude-ops@` reports `stale path`;
  rerun the provisioning apply (melodic-software/provisioning#670).

## [1.2.0] - 2026-10-02

### Added

- **`inventory.py --reader=regex|parser|compare`** (default `regex`, whose output is unchanged).
  `parser` starts a long-lived node helper (`scripts/js/parser_helper.cjs`, newline-delimited
  JSON on stdin/stdout) and parses every `// @bun` module of the bundle with acorn before the
  extraction runs; a module that does not parse marks the report broken. `compare` runs both
  readers and records every difference under `reader.compare`, classified by
  `compare_reports.py`; a `value->value` difference marks the report broken. In this release the
  parser checks coverage only and the values still come from the regex reader; the binding and
  write lookups move to the parser in later phases of #5640. On Claude Code 2.1.287 all 2,158
  modules parse, the parser adds about 3.4 s, and the two readers' reports match.
- **The parser's packages install on first use and are never vendored.** `scripts/js/` commits
  only `package.json` and `package-lock.json` (acorn 8.18.0, eslint-scope 9.1.2). The first parser
  run copies both into `<base>/inventory-parser/<lockfile hash>/` and runs
  `npm ci --ignore-scripts`; the base is `--deps-dir`, else a harness-ops `$CLAUDE_PLUGIN_DATA`,
  else the checkout's `.work/harness-ops` when run from a marketplace checkout, else
  `~/.claude/plugins/data/harness-ops-melodic-software`. Missing npm, a failed install, or a
  helper that does not load leaves the binary source unavailable with
  `parser reader broken: <reason>; run: <command>`; missing node says to install Node.js and
  rerun. Either way `--self-check` exits 1 and nothing falls back to the regex reader. Install
  directories a killed install left half-built are removed once they are older than twice the
  `npm ci` timeout. `python3 parser_reader.py --install` performs the install alone.
  The rule is written up repo wide as `docs/conventions/on-demand-dependencies/`.

### Fixed

- `compare_reports.py` ignores run metadata only under `/sources` itself, so a top-level key such
  as `/sources_summary` is compared; compares flat lists type-sensitively, so `[1]` to `[true]`
  is a change; and treats a value whose source is `literal` or `frontmatter` as resolved even when
  it contains `…`, so a literal `"Wait…"` changing is a `value->value` change rather than
  `unresolved->resolved`.
- `test_fixture_parse.py` finds the installed parser packages on its own and fails instead of
  skipping when `INVENTORY_REQUIRE_ACORN` is set, which CI now sets after installing them.

## [1.1.1] - 2026-10-02

### Fixed

- **`audit-native-overlap` detect scores a built-in plugin surface whose name an earlier lane
  entry held but was filtered out.** Building the native index marked a name seen before
  dropping an empty or `internal` entry, so a later built-in plugin or plugin component of the
  same name was skipped as a duplicate and its overlap candidates were never produced. A name
  is now marked seen only when its entry is kept; a filtered name still gets no fallback
  `plugin_backed` surface, so an internal plugin-backed command stays unscored. The native index
  that seeded pairs and dismissal drift read applies the same selection. On the 2.1.287
  extraction the candidate report is unchanged, since no name there collides that way.

## [1.1.0] - 2026-10-02

### Added

- **The inventory reports what this account and these settings say about each built-in
  plugin.** A full run adds `builtin_plugin_state`: per gate flag, the value cached in
  `${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json` `cachedGrowthBookFeatures` beside the binary default (`cached_present: false` means the
  default applies); per plugin, every user, project and local `enabledPlugins` entry for its
  `<name>@builtin` id and the one that wins, where a file holding any non-Boolean value
  contributes none (`enabled_plugins_rejected`); and the mods rollout flag
  `tengu_plugin_hooks_modules`. Its caveats record that a gate read through the per-process
  `pinnedFeatureValues` pin, as `cc-plugin-diff`'s is, is fixed at session start, so a cached value
  read later can differ from what a running session uses.
- **Five native-overlap seed pairs for built-in mods.** `cc-plugin-claude-test` with
  `testing:run-e2e` and `playwright:playwright`, `cc-plugin-you-should-know` with
  `discovery:blindspot`, `cc-plugin-responsive-mode` with `writing:be-concise`, and
  `cc-plugin-mermaid` with `visualization:visualize`.

## [1.0.2] - 2026-10-02

### Fixed

- The `machine-profile` `argument-hint` uses Claude Code's official bracket notation: it keeps
  alternatives inside brackets with an unspaced `|`.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [1.0.1] - 2026-10-01

### Added

- **A harness for proving an inventory reader change alters only the values it means to.**
  `compare_reports.py` diffs two inventory reports, ignores run metadata, and classifies each
  changed value as `wrong->unresolved`, `unresolved->resolved`, `value->value`, added or
  removed; a `value->value` change exits 1 unless an `--allow` file names its JSON pointer
  with a reason. `test_reader_findings.py` pins the open #5640 findings (array mutation
  through a method call or call argument, an arrow earlier in the statement leaving a spread
  partial, and declaration text in a string or comment hiding a write) by the reader's
  current result, so a reader fix fails them loudly until the pin becomes the JavaScript
  result. `test_fixture_parse.py` checks every JavaScript fixture
  the inventory tests feed the reader parses as a module under acorn, when node and acorn
  resolve, and lists the 47 tests whose fixtures do not yet.

## [1.0.0] - 2026-10-01

### Changed

- **BREAKING: the plugin is renamed `claude-ops` → `harness-ops`.** Claude Code 2.1.287's
  `claude plugin validate` rejects third-party plugin names starting `claude-`. The marketplace
  `renames` map rewrites `claude-ops@melodic-software` in `enabledPlugins` and `pluginConfigs`
  (Claude Code 2.1.193 or later); run `/plugin install harness-ops@melodic-software` once and use
  `/harness-ops:*` in place of `/claude-ops:*`. Saved state under
  `~/.claude/plugins/data/claude-ops-melodic-software/` (hook-failure-audit markers, the machine
  profile, the known-issues registry, plugins-sync runs) is not moved: move it to
  `harness-ops-melodic-software/` before uninstalling the old plugin. The unqualified
  `~/.claude/plugins/data/claude-ops` fallback is now `.../harness-ops`.
- `hooks/claude-ops-paths.sh` and `hooks/claude-ops-test-helpers.sh` are renamed
  `harness-ops-*`, and the retirement id `claude-ops-r001` is `harness-ops-r001`, since the
  contract validator requires the plugin-name prefix. The lane-telemetry comment sentinels
  (`<!-- claude-ops:lane-telemetry marker=... -->`, `claude-ops:restart-consumer`) keep their old
  spelling, because existing GitHub comments match on them.
- The provisioned OTEL prune task (melodic-software/provisioning#669) reads the plugin key
  `claude-ops@<marketplace>` from `installed_plugins.json`, so it fails until provisioning reads
  `harness-ops@<marketplace>`. `probe-observability-state.sh` recognizes a launcher naming either
  key.

## [0.82.0] - 2026-10-01

### Added

- **The inventory lists Claude Code's built-in plugins (`cc-plugin-*@builtin`).** A new
  `builtin_plugins` lane reads each plugin the binary registers: its id, description, the
  conditions under which the loader requires it, its default-enabled state, the feature flags its
  availability gate tests, and its skills, agents, commands and hook events with names and
  descriptions. Each field carries a `_source`, and anything the read cannot resolve is listed in
  the plugin's `partial` and degrades the lane. The lane has its own integrity entry, so
  `--self-check` covers it. On Claude Code 2.1.287 it reads 11 plugins. `audit-native-overlap
  detect` now scores each built-in plugin and its components as plugin-backed built-ins.
- **A seeded overlap pair for the built-in `cc-plugin-agents-md` plugin.** `canonical-pairs.json`
  proposes it against `/instruction-placement:migrate`.

## [0.81.1] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree. The `machine-profile` skill and the README cite its design document by commit permalink.

## [0.81.0] - 2026-10-01

### Added

- **`probe-observability-state.sh --otel-store` reports the scheduled prune task.** A sixth line,
  `prune-task:<state>`, reads the Windows `ClaudeCodeOtelPrune` task from `schtasks /query /xml`:
  `provisioned` only when pwsh runs the full provisioning launcher signature, `missing`, `disabled`,
  `stale path` when a hand-registered action names a prune script that no longer exists,
  `hand-registered` while it still does, or `unrecognized action`. Off Windows it reads
  `n/a (not Windows)`. The line carries no text from the task, because it reaches model context,
  and a UNC path is never tested. The observability skill flags every state but `provisioned` and
  `n/a`.

### Changed

- **The OTEL prune's Windows setup points at the provisioned task.** `operator-setup-retention.md`
  drops the hand `schtasks /create` recipe, which named the versioned plugin path and broke after
  every plugin update. It now describes `ClaudeCodeOtelPrune` as machine provisioning registers it
  (melodic-software/provisioning#669): a daily launcher that reads the user-scope claude-ops
  `installPath` from `installed_plugins.json` on every run, so plugin updates need no
  re-registration. The doc records the three names the two repositories share: the plugin, the
  in-plugin script path and `CC_OTEL_STORE`.

## [0.80.3] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library, the `hook-failure-audit.sh` comment beside `hook::require_jq` now says the missing-`jq` notice is once per session and agent, and the `claude-ops-paths.sh` comment says the same of the skill-usage bad-scope, bad-config and no-destination notices (comment wording only, no behavior change).

## [0.80.2] - 2026-10-01

### Security

- **The observability prune scrubs `prompt_text` from cold OTEL rows.** Claude Code 2.1.287 adds
  `prompt_text`, a copy of `prompt`, to the `user_prompt` event. Cold compaction stripped only the
  `prompt` and `user_prompt` attribute keys, so prompt text reached the cold Parquet tier. It now
  strips `prompt_text` from log and span attributes too, unless `CC_OTEL_COLD_KEEP_USER_PROMPTS=1`.
  Cold files already written under 2.1.287 keep the attribute: run
  `prune-otel-store.sh --scrub-cold` to rewrite them in place with the same scrub, keeping every
  row (`--dry-run` lists them first). A normal prune prints a notice while any cold file still
  holds prompt content. Deleting the affected `cold/*.parquet` files remains the fallback.

## [0.80.1] - 2026-10-01

### Changed

- **The inventory is validated against Claude Code 2.1.287.** Every lane extracts ok on that
  build, so `VALIDATED_AGAINST` is now `2.1.287` and the self-check reports `ok` instead of
  `degraded`. The one surface change is the hidden built-in command `/plugin-types`, which the
  2.1.287 build no longer ships; its dismissed overlap with `code-metrics:audit-type-debt` is
  removed from the native-surfaces store.

## [0.80.0] - 2026-10-01

### Added

- **`/claude-ops:machine-profile` records what this machine has and reports when it changes.** It discovers machine facts and per-tree identity domains, stores them as a profile with the observation behind every value, and diffs the stored profile against the host. Read-only unless the operator confirms: `record --confirm` writes the profile and `apply --confirm` prints what to hand to each setup. It never installs and never reapplies a stored value on its own.

## [0.79.4] - 2026-10-01

### Fixed

- **The inventory reads the Explore and Plan agents' full disallowed-tools list on Claude Code
  2.1.286.** A `...spread` inside `tools` or `disallowedTools` now resolves to the binding its own
  module and scope see, by the same rule name and field resolution use. Before, it took the
  nearest same-name binding in the bundle, an unrelated call on 2.1.286, so the shared entries
  (the Artifact tools among them) were dropped and the field read `partial`. A spread whose
  binding is not an array literal, or is assigned anywhere else (a conditional write in the same
  block, a nested block, another function, or an expression-bodied arrow), still reads `partial`.

## [0.79.3] - 2026-10-01

### Fixed

- **A missing executable is classed as a hook launch failure.** Claude Code 2.1.285 reports a
  hook whose command is not on `PATH` as `Executable not found in $PATH`; the unsurfaced hook
  failure audit now classes that record as a launch failure instead of a completed non-zero exit.

## [0.79.2] - 2026-10-01

### Fixed

- **The inventory no longer reports a phantom built-in command `string` on Claude Code 2.1.286.**
  A command, bundled-skill, subagent or tool name held in an identifier now resolves only when the
  binding that read sees, by the module and scope rule, is that string constant. A name bound to a
  conditional or a call, or a constant in another module, stays unresolved; before, the nearest
  string constant anywhere ahead won, so the skill loader's `Vt=$t?smt(e):e` read an unrelated
  `Vt="string"`. `VALIDATED_AGAINST` is `2.1.286`.

## [0.79.1] - 2026-10-01

### Fixed

- **A local declaration shadows an imported name in the inventory.** A name the module imports
  but the reader's own enclosing block declares now resolves as a runtime value, not through the
  import to the exporting module's value.
- **A `for` head's `let`/`const` shadows outer names in the loop body.** `for (const x of ...)`,
  `for (let i = 0; ...)` and `for await` bind their names for the body only, so a same-named
  outer binding no longer supplies the value. This includes an unbraced loop body and a binding
  named `of` or `in`.

## [0.79.0] - 2026-10-01

### Added

- **`/claude-ops:check` reads whether `node` and `jq` resolve for the claude-ops hooks.** The skill is model-invocable, read-only and never installs. `prerequisites.json` now points its `node` row at it and declares `jq`, so the fleet report and the per-plugin check read the same list. The `jq` notices in `hook-utils.sh` name `/claude-ops:prerequisites` when the claude-ops plugin is installed.

## [0.78.2] - 2026-10-01

### Fixed

- **`changelog`, `known-issues`, `lanes`, `observability` and `plugins` spokes no longer cite bundled files through the literal plugin-root token.** The token is substituted in SKILL.md bodies, not in the `context/` files the model reads as plain bytes, so a command copied from one resolved to nothing. Script and data paths inside a skill now read `<skill-dir>/...`, and the `known-issues` recommendation-basis link text is the relative path. Prose that names the variable keeps the token. `known-issues`, `lanes`, `observability` and `plugins` gain a `## Spoke paths` section saying `<skill-dir>` is the skill's directory.

## [0.78.1] - 2026-10-01

### Fixed

- **A declined `ask` install gap stays in the report.** Re-entering with zero or partial picks
  now lists the plugins left uninstalled under `Action needed`, and the plugins skill states that
  a dismissed or unanswered multi-select re-enters with an empty id list.

## [0.78.0] - 2026-09-30

### Added

- **Native drift files unresolved descriptions.** `native_drift.py summarize` records the
  extraction's `integrity.undetermined.description_unresolved` names, and `diff` adds an
  `unresolved-description` item for each name the previous summary did not list, so a release
  that adds a description shape the inventory cannot read is filed instead of absorbed.

### Fixed

- **The inventory resolves built-in descriptions built by a call with arguments.** A tool's
  `description()` method that passes a runtime value into a function (`kbr(RTe())`,
  `gLr(void 0)`) is followed into that function, each plain parameter bound to its resolvable
  argument and every other one a runtime value, and template
  substitutions, `||`/`??` fallbacks, parenthesized parts and `[...].join()` arrays now resolve.
  On Claude Code 2.1.285 the unresolved descriptions drop from 14 to 1 (`design`, whose text
  reads a table keyed by a runtime mode, stays unresolved).
- **Identifiers resolve by module.** The bytecode bundle repeats minified names from module to
  module, so a name resolves through its import to the exporting module, or inside its own module;
  a substitution such as `workflow-authoring`'s `${jd}` now reads `Workflow`, never a foreign
  `host_exit`.
- **Detect scores a tool's words and user-facing name.** A PascalCase native name
  (`ClaudeDesign`, `EnterWorktree`) is scored as its words, and `user_facing_name` is scored
  beside the description (it does not join the dismissal fingerprint), so a surface without a
  resolvable description is still paired on its name, user-facing name and search hint.

## [0.77.4] - 2026-09-30

### Changed

- **`audit-install-state` reads unreferenced plugin-cache versions through a shared `lib/plugin_cache_versions.py`.** The module is byte-identical with the copy in `disk-hygiene`, and `scripts/check-cross-plugin-source-drift.sh` fails if the copies diverge. The report is unchanged.

## [0.77.3] - 2026-09-30

### Changed

- **`observability` and `inventory` descriptions fit the 500-character listing budget.** `observability` keeps its `explain-usage` route phrase and its sibling boundaries ([#4661](https://github.com/melodic-software/claude-code-plugins/issues/4661)).

## [0.77.2] - 2026-09-30

### Fixed

- **`audit-native-overlap generate` marks a `native description:` evidence line that carries an
  em dash with an `ai-slop-ignore` comment.** The description is quoted verbatim, so the dash stays
  and the ai-slop audit skips that line instead of reporting it. A multi-line description is marked
  on each physical line that carries a dash. Authored evidence lines are never marked.

## [0.77.1] - 2026-09-30

### Changed

- **The `hook-failure-audit` Stop row runs in shell form.** The detector that reports unsurfaced hook failures no longer depends on `node`, the launcher whose absence it must report. The README and `/claude-ops:setup` name the exception.

## [0.77.0] - 2026-09-30

### Changed

- **`audit-install-state` caps `unreferenced_versions` in the JSON report.** The report lists at
  most 25 entries and adds `unreferenced_versions_total` and `unreferenced_versions_truncated`;
  `--versions-out <file>` writes the full list. The schema is `claude-install-state/4`, and
  `SKILL.md` documents the capped contract.

## [0.76.0] - 2026-09-30

### Changed

- **`changelog apply` hands decisions off instead of implementing them.** After the scope gate, a
  row that fits the session goes through `/planning:plan`, `/implementation:implement` and
  `/verification:confirm`, one PR per owner plugin. A row too large for the session is filed
  through `/work-items:track` and worked later in its own PR. A stage whose plugin is missing is
  reported as not executed, not done by hand. The phases are now ingest, explore, research, scope
  gate, hand off, native-surface drift.
- **The description, router and README describe `apply` as in-scope execution plus handoff**, not
  a full integrate pipeline.
- **Filing and the read marker are gated.** Rows too large are filed only after the user confirms the
  batch. The ledger PR advances the marker only past releases whose rows are all applied in a merged
  PR, nominated, recorded as declined or deferred, or filed.
- **Eval 2 checks the handoff**: `apply` scopes the range and hands off, and does not plan,
  implement or close issues itself.

### Removed

- **The plan, implement, verify and close-issues phases of `changelog apply`.** Planning and
  implementing a change belongs to the stage skills, and closing issues by matching a title
  to a changelog item is gone with them.

## [0.75.2] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.75.1] - 2026-09-30

### Changed

- **Hook event log budget records Windows Git Bash figures.** `reference/hook-log-budget.md` and
  the README replace the unmeasured Windows placeholder with the captured spawn floor, parallel
  wall time, append integrity and `ls -t` tie. The switch stays off by default.
- **`measure-hook-log-budget.sh` times S through the bash the launcher spawns** and records
  `invoking_bash_path`, `invoking_bash_native_path`, `launcher_bash_path`, `uname_s` and the PATH
  bash's own floor. On Windows the launcher resolves Git's `bin\bash.exe` wrapper, not the
  `usr\bin\bash.exe` on PATH, so a floor taken with the PATH bash understated S. The two native
  paths print in `cygpath -m` form (`C:/Program Files/Git/bin/bash.exe`), which the
  shell-portability gate does not read as a GNU `\b` regex escape.

## [0.75.0] - 2026-09-30

### Changed

- **`changelog-status` fetches the Claude Code changelog through `scripts/fetch-docs.sh`** (a synced
  copy of the shared fetcher) instead of calling `curl` on the changelog URL directly, so the fetch
  is verified against the publisher's index and recorded in a manifest like every other docs read.

## [0.74.1] - 2026-09-30

### Fixed

- **`plugins` evals name the route.** Two undefined-qualifier expectations now name the `claude plugin` CLI command or `converge` action a grader must find ([#5394](https://github.com/melodic-software/claude-code-plugins/issues/5394)).

## [0.74.0] - 2026-09-30

### Added

- **`changelog` has a surface-discovery script**, `scripts/discover-surfaces.sh [root]`. It prints
  `repo-shape: marketplace|consumer`, then one line per surface class present with its count and
  glob, and reports how many vendored skill files it excluded. It recognizes marketplace,
  standalone-plugin and consumer repos, and counts skills and conventions by their `SKILL.md` and
  `README.md` files. Covered by
  `scripts/discover-surfaces.test.sh` and a consumer fixture.
- **`changelog` has an eval that runs discovery on both repo shapes**: the marketplace shape on this
  repo and the consumer shape on the fixture.

### Changed

- **`changelog` explore runs the discovery script** and greps only the classes it prints, where it
  read a fixed surface list.
- **`context/repo-surfaces.md` is an examples spoke**: per-class examples of what an item changes,
  not a checklist. A class the script does not print does not exist in the repo.

## [0.73.1] - 2026-09-30

### Changed

- **`changelog apply` files native-drift items without a `native-drift` label.** The body's
  `native-drift:<kind>:<surface>:<component>` key already finds every item (on GitHub,
  `gh issue list --state all --limit 1000 --search '"native-drift:" in:body'`), so the label step and its two recorded facts
  are gone.

## [0.73.0] - 2026-09-30

### Added

- **`hook_events_max_bytes` option** (default 10 MiB) sets the size at which the telemetry sink
  rotates the shared `hook-events.jsonl`. It reaches the sink only when a claude-ops hook emits the
  envelope; an emitter in another plugin that runs the sink keeps the default.

### Fixed

- **The shared `hook-events.jsonl` no longer grows without bound.** The telemetry sink now rotates
  it to `hook-events.jsonl.1` (replacing any older `.1`) under its existing append lock once it
  passes `hook_events_max_bytes`, so the pair stays near twice that. Rotation runs whether or not
  the per-session event log is enabled, which the SessionEnd retention sweep never covered for this
  file. `observability` clean and its state probe treat the rotated file like the live one, and the
  README and observability references describe the cap. `clean` prunes the rotated file under the
  live file's lock, so a concurrent rotation cannot be overwritten by the pruned copy.

## [0.72.1] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.72.0] - 2026-09-30

### Changed

- **Bundled scripts follow the using-scripts checklist.** Failures now surface as one stderr line
  and a specific exit code instead of a traceback or a silent exit 0, `--help` no longer depends on
  `jq`, `gh` or `git`, and unknown-argument errors end with `(see --help)`.
- **`clean.sh` exits 1** when a file could not be pruned or the OTEL delegate failed, and exits 2 on
  an empty or missing value flag. An empty `--keep-days` used to remove every session file.
  `--dry-run` reports a file it would skip because a line is not valid JSON.
- **`check-all.sh` exits 2 without `gh` or `jq`**; it used to exit 0 with every row `FETCH_FAILED`.
- **`check-prerequisites.sh --help` writes to stdout**, and a missing `python3` exits 2 with a named
  message.
- **`overlap.py detect --out` writes its `wrote <path>` line to stderr**; stdout is empty.
- **`registry_manager.py`** gains an opt-in top-level `--dry-run` and no longer creates the data
  directory on a read; a non-object `registry.json` or a failed write exits 2 with a message.
- **`machine-behavior.sh` caps the `worktrees:` list at 50** and gains `--max-worktrees N` (`0`
  lists all); `worktree-count` is unchanged.
- **`sync-run.sh` runs the `claude` CLI with stdin closed**, so a marketplace-declared-command
  confirmation fails and is journaled instead of waiting for input.
- **`fleet-state.sh` and `cache-content-check.sh` accept `--help`**; it used to exit 2.
- `inventory.py`, `install_state.py`, `audit_skill_visibility.py`, `overlap.py` and
  `native_drift.py` report an unwritable or unreadable path or a malformed `--now` as one stderr
  line and exit 2 (1 for `overlap.py`), and the visibility churn probe has a 15 s timeout.

## [0.71.3] - 2026-09-29

### Changed

- The prerequisites skill's Next section points at the check skill of every formatter and linter plugin that has one, `/actionlint:check` included.

## [0.71.2] - 2026-09-29

### Changed

- **`observability`'s description opens with a presence-gated routing clause for the bundled
  `explain-usage` skill.** It routes a quick plain-language breakdown of this session's tokens to
  `explain-usage` and keeps cross-session trends, cost, hooks, and anything the local telemetry
  stores hold, the split its Boundary section states.
- **Boundary bullets for native surfaces no longer assert that the surface ships with Claude
  Code.** The `doctor` bullets in `audit-install-state`, `audit-performance` and
  `audit-skill-visibility`, and the `explain-usage` bullet in `observability`, keep the provenance
  class, what the surface does and how it is invoked, in the native-references template form.

## [0.71.1] - 2026-09-29

### Fixed

- **`changelog apply` Phase 7 files nothing in a repository with no overlap store**: `overlap.py
  self-check` exits `3` there in report-only mode, which the phase read as a passing run, so it
  filed tracker items and replaced the baseline. `native_drift.py diff` now marks such a run
  `report_only`, moves its items to `unfiled`, and the phase keeps the previous baseline.
- **`native_drift.py` rejects wrong-shaped JSON with exit `2`**: a summary, detect report, store
  or inventory that parsed but lacked its shape (a top-level `[]`, a string where an object
  belongs) raised a traceback with exit `1`.
- **`native_drift.py` hardens its inputs and the facts it hands a filed body**: leaf types
  (aliases, markers, descriptions, store row names and classes, candidate keys), the store's and
  the detect report's schema and required fields, deeply nested JSON and oversized integer
  literals all exit `2`, and any type error left over exits `2` rather than a traceback. Each fact
  is one line without backticks, and each item carries a `quote` block that sets every fact in a
  code span, so upstream text cannot forge a `Drift key:` line and suppress a filing. `diff` has
  no default for `report_only`.
- **`inventory --docs` stops reading the tools table at the next heading**: when the table's rows
  stopped matching (tool names without backticks), the parser read on through the page and took a
  later backticked row as the table, reporting every tool `undocumented` instead of the block
  `broken`.

## [0.71.0] - 2026-09-29

### Added

- **`CC_OTEL_HOT_MAX_MB` caps each hot OTEL store file.** `prune-otel-store.sh` applies the size cap
  as a fallback when age-based pruning alone leaves a hot file over the limit, because the
  collector's file exporter appends and cannot rotate.
- **`probe-observability-state.sh --otel-store` reports cold size and last-prune age**, beside the
  per-file hot sizes it already printed.

### Changed

- **`operator-setup-retention.md` states measured store sizes**, the hot size cap and the file
  exporter's append-only limit, replacing the earlier cold-store estimate.

## [0.70.0] - 2026-09-29

### Changed

- **`audit-native-overlap` fingerprints the native side on the text detection scores**: each
  registration's `description`, `argument_hint`, and `search_hint`, whitespace-collapsed. It hashed
  the description alone, so a built-in tool with no description fingerprinted as an empty string
  and a hint change never resurfaced its dismissal. Surfaces with no hints keep their fingerprint;
  the stored dismissals were recomputed.

## [0.69.0] - 2026-09-29

### Added

- **`inventory` has built-in subagent and tool lanes** (`builtin_agents`, `builtin_tools`), each
  with its own integrity status and canaries (`general-purpose`, `Explore`, `Plan`,
  `statusline-setup`; `Bash`, `Read`, `Edit`, `Write`, `WebFetch`). Agent types and tool names
  resolve from their constants at runtime. Agents carry the roster status (`default`,
  `conditional`, `absent`), tool lists and model; tools carry deferral, gating and search hints,
  and factory-built tools are counted, not guessed.
- **`inventory --docs` cross-checks tools** against the tools reference in a nested block with its
  own status; `--tools-docs-file` reads the page from a file.
- **`audit-native-overlap detect` scores built-in subagents and tools** as the `builtin-agent` and
  `builtin-tool` classes when the inventory carries those lanes. The store accepts `route` only for
  both.

### Fixed

- **`inventory --docs` parses table rows in linear time.** The tools and commands row regexes
  backtracked super-linearly on long whitespace runs (seconds per row well under the 8,000-character
  row cap); both now match only the first cell and split the rest with string methods, with the
  same rows parsed from the live pages.

## [0.68.0] - 2026-09-29

### Added

- **`changelog apply` files native-surface drift.** A new Phase 7 runs the inventory self-check, a
  `--binary-only --docs` extraction, and overlap `detect` and `self-check`, then
  `scripts/native_drift.py` diffs the result against the previous run's summary (kept at
  `<memory_dir>/claude-code-changelog/native-surface-summary.json`): surfaces added, removed,
  renamed or reclassified, invocability and marker changes, docs cross-check changes, and new
  overlap candidates. It files one work item through `/work-items:track` per new candidate with no
  store row or dismissal, per store row whose recheck trigger fired, and per degraded or broken
  self-check; a self-check degraded only by a newer CLI proposes revalidation. Each item carries a
  `native-drift:<kind>:<surface>:<component>` key that dedupes against open items. Unattended runs
  file without asking; interactive runs list the items and file on one confirmation.
- **Native-drift filing is bounded.** A summary written without a `detect` report records
  `detect: null` and never becomes the candidate baseline, so it cannot make every candidate look
  new. More than 10 items (`--max-items`) needs a person's confirmation; unattended runs file one
  `batch-overflow` item instead. Dedupe matches the exact `Drift key: <key>` line (`has-key`), so a
  key never matches its prefix siblings. Each fact is clipped to 300 characters and treated as
  quoted data, and an optional input path that is not a file warns on stderr.

## [0.67.0] - 2026-09-29

### Added

- **`audit-native-overlap` learns from dismissals.** A new `overlap.py dismiss` subcommand records
  a human's ruling that a candidate pair is not an overlap, with its reason, the Claude Code
  version it was ruled against, the date, and a fingerprint of each side's description. `detect`
  suppresses a dismissed pair and counts it under `discovery.suppressed` until either description
  changes, then lists it again flagged "resurfaced: description changed". A pair with a verdict
  row never resurfaces. Every candidate now carries both fingerprints.
- **The store takes an optional `dismissals` list.** The self-check validates each dismissal and
  rejects one beside a verdict row for the same pair; `generate` renders a Dismissed section in
  the registry view.
- **Dismissals are checked every run and validated strictly.** `detect` checks every dismissal
  against the current descriptions, including a pair that no longer scores above the discovery
  cut, and lists one whose surface or component is gone under `discovery.dismissals_orphaned`.
  `dismiss` accepts only a component this repo has, named by plain name segments. The store
  rejects a path-like component name, a reason over 300 characters, and a version, date, or
  fingerprint with trailing characters, and the Dismissed table escapes markdown in every cell.
- **Eval cases** for `inventory` answering "is /foo real" under a degraded lane and classifying a
  command the docs mark removed, and for `audit-native-overlap` recommending `suggest` for a
  user-only surface and suppressing then resurfacing a dismissed pair.

## [0.66.2] - 2026-09-29

### Added

- **`observability` carries a Boundary section for the bundled skill `explain-usage`.** When it
  resolves, it answers where this session's tokens went in plain language; this skill keeps local
  telemetry, cross-session trends, hooks, and cost.

## [0.66.1] - 2026-09-29

### Fixed

- **`/claude-ops:audit-skill-visibility` resolves `bash` through `PATH` when enumerating managed
  scope.** On Windows a bare `bash` reached the WSL relay in `System32` instead of Git Bash, so the
  managed-scope read failed. The name now goes through `shutil.which`, and a missing `bash` reports
  the managed scope as unreadable. The audit suite runs on `windows-2025` in CI again.

## [0.66.0] - 2026-09-29

### Added

- **`inventory` reports every built-in surface's arguments and invocability.** Commands, bundled
  skills and bundled workflows carry `argument_hint`, `user_invocable` and `model_invocable`,
  resolved from the bundle; a value the bundle computes at runtime is `null` and counted under
  `integrity.undetermined`, never guessed.
- **`inventory` has a bundled-workflows lane** (`bundled_workflows`, canary `deep-research`) with
  its own integrity status.
- **`inventory --docs`** fetches the live commands page and changelog and classifies each name:
  documented, undocumented, alias, removed in the docs, removed but still registered, or
  docs-only, with kind and alias disagreements. A fetch failure degrades that block only.
  `--docs-file` and `--changelog-file` run it offline.
- **`audit-native-overlap detect` discovers candidates** by scoring every native surface against
  every repo skill and agent (`--threshold`, `--top-k`), beside the seeded pairs. Each candidate
  carries `invocable_by` and a `recommended_integration` label: a user-only surface is
  recommended as `suggest`. A label is never a verdict.

### Fixed

- **`inventory` extraction on Claude Code 2.1.284.** Template-literal substitutions are now read as
  code, so a quote inside a regex in `${...}` no longer desynchronizes the brace reader (15 of 152
  commands resolved before). `registerSlidesSkill`, literal-table skill rosters and
  constant-named commands resolve. Validated against 2.1.284.
- **`inventory --docs` bounds untrusted text.** A fetched body over 16 MB degrades the docs block
  instead of loading, and a table row over 8,000 characters is skipped, so a malformed page
  cannot stall the parser on regex backtracking. A body truncated after its headers
  (`http.client.HTTPException`) degrades the block instead of raising.
- **`audit-native-overlap detect` scores a plugin-backed command once**, under its plugin-backed
  class and with the description the extractor enriched it with, instead of adding a bare second
  surface.
- **A model-invocable bundled workflow is recommended `route`, never `wrap`**, matching the store
  rule that rejects `wrap` on a bundled-workflow row.

## [0.65.0] - 2026-09-29

### Added

- **`/claude-ops:audit-install-state` reports `unreferenced_versions`.** Each plugin cache version
  directory that no `installPath` in `plugins/installed_plugins.json` references is listed with its
  `bytes`, `.orphaned_at` marker age, and whether it is past the 14-day sweep window. Report-only:
  removal stays with `/disk-hygiene:clean`. A missing or unparsable registry yields an empty list
  and a note, so an empty list reads as "not checked". The report schema is now
  `claude-install-state/3`, and `content_read_paths` lists only the registry and markers actually
  opened. Marker reads refuse symlinks and non-regular files.
- **A note that a running session keeps the plugin version it loaded**, so hook and guard messages
  can name the previous version's path after an update until the session restarts.

## [0.64.3] - 2026-09-29

### Fixed

- **`audit-native-overlap` rejects a baked description phrase on a model-disabled suggest row.** A
  bundled skill the model cannot invoke, routed by an integration suggest, has no listing entry for
  a phrase to live in, so the integration check now reports the combination as a problem.
- **`audit-install-state` and `audit-skill-visibility` descriptions drop the doctor route phrase**,
  matching the rule above.
- **The three `doctor` registry rows drop the budget caveat and the evidence that assumed a baked
  phrase**, so the registry no longer describes a routing phrase that does not exist.

## [0.64.2] - 2026-09-29

### Fixed

- **The prerequisites check reads the plugin listing from a file, so a large fleet is fully
  checked.** The listing was passed through an environment variable, and a listing over the
  Linux per-variable limit (128 KiB) made the launch fail and the table print only part of the
  fleet. Output from `claude plugin list --json` that is not a JSON list now exits 2 with an
  error instead of falling back or printing a partial table.

## [0.64.1] - 2026-09-29

### Fixed

- **`/claude-ops:setup` no longer quotes the config-cascade sentence "No plugin writes the consumer's `.gitignore`".** The convention now names its exceptions.

## [0.64.0] - 2026-09-29

### Added

- **`/claude-ops:changelog diff` emits decisions grouped by owner surface, not a triage of items.**
  Each row carries one of five action lenses (`correct`, `replace`, `adopt`, `note`, `skip`) and
  the sentence its lens requires: the false-versus-true pair for `correct`, the problem solved for
  `replace` and `adopt`. `skip` items leave no row and count toward the read. A docs-lag section
  lists where the changelog and the docs page disagree, with the changelog cited as the newer
  source.
- **Decisions have named homes.** Corrections go in the owning plugin's CHANGELOG, replace
  candidates are nominated to the `audit-native-overlap` gate and never written by a run, and
  adoptions, declines and the read marker live in `docs/upstream/claude-code.md`.
- **`diff` saves its working set** under `<memory_dir>/claude-code-changelog/<range>/`, and `apply`
  reads it back, re-fetching only what a recheck trigger names.
- **New `context/decisions.md` spoke** for decision rows, decision homes, the fan-out shape and
  persistence. An eval covers decisions grouped by owner surface, with a fixture release and
  owner-surface list.

### Changed

- **The classification rubric is the five action lenses** in place of the P1/P2/P3 priority tiers.
  `adopt` gains a defer-pending-probe outcome with an evidence bar, and `replace` covers a harness
  behavior that overlaps a component with no routable native surface.

## [0.63.36] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.63.35] - 2026-09-29

### Added

- **Node.js on PATH is declared as a requirement.** The README Requirements section, a `node`
  row in `/claude-ops:setup check` and a `prerequisites.json` entry (so `/claude-ops:prerequisites`
  reports it) say that every hook row starts through `node hooks/exec-bash.mjs` and that the hooks
  do not launch without it.
- **Hook-log budget harness** ([#3757](https://github.com/melodic-software/claude-code-plugins/issues/3757)).
  `hooks/measure-hook-log-budget.sh` times the kill-switch read, the parallel wall of 30
  events, 4 KB and 16 KB appends, same-second `ls -t` and the late-EOF stall on the host it runs
  on, through the registered `node exec-bash.mjs --require-true` command. It rejects an option
  with no value instead of looping. `reference/hook-log-budget.md` keeps the Windows column
  `unmeasured` until a capture stamped `host: windows-git-bash` is pasted there; no Windows
  figure is claimed. The event log stays off by default. The README's event-log paragraph
  now describes the node launcher rows instead of shell form. It exits 2 with a bash 5
  requirement message when `EPOCHREALTIME` is unset (macOS `/bin/bash` 3.2).
- **`audit-native-overlap` scans plugin manifest descriptions** for an ungated presence clause,
  as it does skill descriptions; the finding stays an advisory.

### Fixed

- **The prerequisites check reads enablement from `claude plugin list --json`** when `claude`
  is on PATH, keeping user and managed rows and only the project and local rows for the current
  project, with the most specific scope winning per plugin; it calls `claude` directly when
  `timeout` is not installed. The settings-merge fallback now skips
  a whole file whose `enabledPlugins` holds a non-Boolean value, as Claude Code does. The Next
  section drops its placeholder bullet and names the three model-invocable formatter checks; a
  check that a setup skill owns is human-only, so the person types it and the model relays it.
- **The `audit-skill-visibility` test runs the `--installed` contract on cygpath hosts** instead
  of skipping it with an exit-0 block on Git Bash.

### Changed

- **`--permission-prompts none` denial is stated as unprobed.** The lanes Record, the primitives
  paragraph and the launcher comment say the flag is documented for print mode and unattended
  runs, that `--bg` accepts it, and that denial in a `--bg` lane has not been probed. Launcher
  behavior is unchanged. The lanes skill keeps the `--resume <id> --bg` record; the
  `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` and `/advisor` declines are ledgered in
  `docs/upstream/claude-code.md`.
- **The `/doctor` claim in `audit-performance` is narrowed:** the engine reads no transcripts,
  and whether `/doctor` prints a per-hook history is not established. The suggest sentences in
  `audit-install-state`, `audit-performance` and `audit-skill-visibility` carry their own
  four-part records inline.
- **Argument hints** on `observability` and `audit-skill-visibility` use tokens their Full form
  defines, `audit-install-state` moves its root default and `--csv` rule into an Arguments line,
  and the three audit skills state that `unattended` is consumed by the skill and never passed
  to the engine.
- **`audit-native-overlap` names `/skill-quality:check`** in its Apply step, and sibling
  pointers are restored.
- **`scope-semantics.md` records the partial orphan-sweep observation.** The 2.1.270 debug log
  shows the sweep visiting removed marketplaces' cache folders; removal of the marked version
  directory stays unobserved.
- **`canonical-pairs.json` no longer carries the sandbox-mask-file nomination** in the `doctor`
  and `audit-install-state` `why`; `docs/upstream/claude-code.md` holds it.
- **CHANGELOG history:** duplicate entries collapsed, false claims corrected and missing
  headings restored in earlier entries.

## [0.63.34] - 2026-09-29

### Fixed

- **The OTEL prune trims the store on Windows
  ([#5232](https://github.com/melodic-software/claude-code-plugins/issues/5232)).** A
  backslash `CC_OTEL_STORE` (as Machine-scope env delivers it) is normalized to forward
  slashes, since `awk -v` stripped the backslashes and the trim could not write its temps.
  Cold compaction of log records emitted without tracing no longer fails: `cc_logs_from`
  reads `traceId`/`spanId` through a by-name struct cast that yields NULL when the key is
  absent, which also fixes the `cc_logs` view on a store with no traced records. A failing
  duckdb or jq step now prints its stderr instead of aborting silently.

## [0.63.33] - 2026-09-28

### Fixed

- **The restart consumer's lock and the OTEL prune sentinel admit one holder on uutils
  coreutils.** uutils `mkdir` (Ubuntu 25.10+) is not atomic: two racing calls can both
  succeed, so two runs could relaunch the same lane or two prunes could overlap. Both keep
  their lock directory, so readers that test for it still work, and now decide the race with
  a token file inside it (`owner-pid`, `owner`) created with bash `noclobber`, an `O_EXCL`
  open. Stale-lock recovery is unchanged.

## [0.63.32] - 2026-09-28

### Changed

- **Argument hints** on `audit-performance`, `audit-skill-visibility`, `changelog`, `inventory`, `known-issues`, `lanes`, `morning-brief`, `observability`, `plugins` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.63.31] - 2026-09-28

### Changed

- **Missing external tools surface to the session, with a model-invocable check (#4240).** A `prerequisite` notice latches once per session and keeps its install route on renewal. Format hooks probe at session start. `/claude-ops:prerequisites` reads each plugin's `prerequisites.json` and does not install.

## [0.63.30] - 2026-09-28

### Changed

- The `audit-performance` spoke `known-performance-issues.md` and the `observability` spoke
  `data-sources.md` open with a Contents block of section anchors, so skill-quality check 26
  (long spoke files carry a table of contents) passes on them. Two prose mentions of `stat` in
  `known-performance-issues.md` carry `portability-ok` comments so the shell-portability gate
  reads them as prose.

## [0.63.29] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.63.28] - 2026-09-28

### Changed

- **The native-surface presence-gate token is `resolves in this session`** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). `audit-native-overlap`'s `GATE_TOKEN` was `resolves in your session`, which kept second person in every description that bakes a native-surface route. Anthropic's skill-authoring best practices say to always write a description in the third person because it is injected into the system prompt. The forward and reverse parity checks, the ungated-presence advisory's suggested fix, and the test fixtures now use the new token. The `audit-install-state` and `audit-skill-visibility` descriptions, which kept the old token after the voice sweep in #4108, carry the new one, as do their bodies, `audit-performance`'s routing line, the `audit-native-overlap` body and evals, and the store evidence in `docs/native-surfaces/records.json`. The native-references convention moves to 3.0.0 for the token change. A baked row whose description still carries `resolves in your session` now fails forward parity (self-check exit 1) until the description is rebaked with the new token.

## [0.63.27] - 2026-09-28

### Fixed

- **`audit-skill-visibility` follows the product on a non-Boolean `enabledPlugins` value.** A
  settings file holding one (`"yes"`, `1`) now contributes none of its `enabledPlugins` keys, so
  its `true` siblings read disabled too, and the other scopes still decide each key. A key only such
  a file names makes its plugin's skills `hidden` with the new cause `settings-file-rejected`; the
  evidence names the file and the offending key. Such a file's `skillListingBudgetFraction` and
  `skillListingMaxDescChars` are left out of the listing budget too. The JSON model's `schema_version` is `1.4.0`.
  Measured with `claude plugin list --json` and `claude doctor` on Claude Code 2.1.280 in a fixture
  config directory; the verification record is in the skill. The `defaultEnabled` record now cites
  the live `settings-reference#enabledplugins` and `plugins-reference#defaultenabled` anchors
  (#4660).
- **`plugins` sync Step 5** cites plugins-reference `#metadata-precedence` for a marketplace entry's
  `defaultEnabled` overriding `plugin.json`, instead of `scope-semantics.md`, which has no such
  content. It also says an id on `missing_from_enabled` is not loading today, with a verification
  record (#4660).

## [0.63.26] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.63.25] - 2026-09-28

### Changed

- **`known-issues search` states the `Basis:` of its SAFE / CAUTION / DO NOT USE verdict**: the
  issue URLs, status-page read, or version output it rests on, or `judgment`, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential verdict is withheld as an open question.

## [0.63.24] - 2026-09-28

### Changed

- **audit-install-state**, **audit-skill-visibility**, **audit-performance:** bake person-invoked `/doctor` and `/skill-doctor` suggest sentences with the `unattended` argument; store rows record `baked.suggest_sentence` ([#4050](https://github.com/melodic-software/claude-code-plugins/issues/4050)). The suggest sentence sits at the end of `audit-install-state` and `audit-performance`, and in `audit-skill-visibility` once at run start (`/skill-doctor`) and once at run end (`/doctor`). Under `unattended` the suggestion is recorded in the report instead of asked.

## [0.63.22] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.63.17] - 2026-09-28

### Changed

- **`audit-native-overlap` `canonical-pairs.json`:** the `doctor` / `audit-install-state` pair's `why` text is reworded. It records that the stale sandbox-mask warning was nominated for a human store verdict, that the audit neither reimplements the warning nor grows a pattern for the mask path, and that the file writes no `records.json` row ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).

## [0.63.16] - 2026-09-28

### Changed

- **`lanes` and `lane-launcher.sh`:** the `--permission-prompts none` record now says the flag denies whatever would still fall through to a prompt, including `AskUserQuestion`, while auto mode keeps deciding. Older CLIs reject the flag, so the launcher omits it there. The launcher comment says the flag is documented for print mode and that the `--bg` form was accepted on Claude Code 2.1.282 ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).

## [0.63.15] - 2026-09-28

### Fixed

- **An unparsable user `settings.json` pauses the retention sweep and warns in `/status`** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). The pause is not silent. A managed settings file, drop-in, MDM plist, or HKLM value that cannot be parsed refuses startup and names the source, from Claude Code v2.1.259 ([settings](https://code.claude.com/docs/en/settings), [managed settings](https://code.claude.com/docs/en/managed-settings)). `audit-install-state` reports that as `managed-settings-unparsable-refuses-start`.
- **`lib/managed-scope.sh` matches the claude-config canonical copy.** Server-managed settings are cached at `~/.claude/remote-settings.json`. The failure read is the Organization policy line in `/status`. Cross-source merge is by key kind, and `sandbox.credentials.awsPairs` and `sandbox.ripgrep` are taken whole since v2.1.257 ([server-managed settings](https://code.claude.com/docs/en/server-managed-settings)).

## [0.63.13] - 2026-09-28

### Changed

- **Unattended lanes and three changelog decisions**
  ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)).
  `lane-launcher.sh` adds `--permission-prompts none` beside `--permission-mode auto` when
  `claude --version` is at least 2.1.259, so the classifier stays and only a prompting call is
  denied. The lanes skill records three declines against the pages read on 2026-09-28:
  `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` (it ignores definition `model` pins), `/advisor` (documented
  for `-p`, not a lane default), and `claude --resume <id> --bg` (the combination is not on the
  cli-reference). `/reload-plugins` is recorded as running in `-p` and SDK sessions from 2.1.260;
  reaching a loop whose skill body is already in context stays unprobed.
  Observability routes a session's likely prompt-cache miss cause to `/usage` and
  `prompt_cache.last_miss_cause` (2.1.260). `audit-install-state` separates a managed settings
  file that refuses startup from a user settings file that pauses the retention sweep, and
  nominates stale sandbox mask files to the existing `doctor` overlap candidate without writing
  a store row.

## [0.63.10] - 2026-09-28

### Added

- **Unattended lanes deny leftover permission prompts** ([#4027](https://github.com/melodic-software/claude-code-plugins/issues/4027)). `lane-launcher.sh` launches with `--permission-mode auto`, and adds `--permission-prompts none` when `claude --version` is at least 2.1.259. Auto mode still decides. The flag is documented for print mode and unattended runs; a probe on Claude Code 2.1.282 showed `--bg` accepts it. Denial behavior under `--bg` is not probed.
- **`/reload-plugins` in headless sessions.** `plugins` `context/scope-semantics.md` records that the command runs in `-p`, the Agent SDK, and the desktop app from Claude Code 2.1.260, only on input typed into the session, and that it does not apply plugin MCP server changes there.

### Changed

- **Lane restart does not use `claude --resume <id> --bg`.** The decline is recorded on `lanes` with the four-part record. Restart stays stop plus a fresh seeded launch.
- **`audit-native-overlap` nominates the stale sandbox-mask warning.** The seeded `doctor` / `audit-install-state` pair names the `claude doctor` warning for 0-byte placeholders a killed session leaves. That note is a candidate, not a verdict.

## [0.63.0] - 2026-09-28

### Added

- **`audit-native-overlap`: every store row carries `integration`**
  ([#4049](https://github.com/melodic-software/claude-code-plugins/issues/4049)).
  The field is `route`, `wrap`, or `suggest`, required beside `verdict`. Class rules:
  a built-in command takes `route` or `suggest`; a bundled skill, plugin-backed built-in,
  or marketplace plugin takes `route` or `wrap`; a bundled skill marked
  `model-invocation-disabled` takes `suggest`; a session skill takes `route`; a `defer`
  verdict takes `route` and overrides the marker rule. `wrap` and `suggest` rows name the
  observed invocation mode in evidence. `baked` gains `native_step` and `suggest_sentence`.
  The generated view renders an Integration column. native-references moves to 2.0.0 for
  the Native step grammar, the suggest sentence, and the built gate-token check.

## [0.62.17] - 2026-09-28

### Changed

- **Machine-profile orchestrator stays parked
  ([#4666](https://github.com/melodic-software/claude-code-plugins/issues/4666)).**
  Do not build a host-fact store that drives the 58 setup skills. Options 2 and
  3 need an invocation-mode class (ii) amendment (#4240). Option 1 is unpaid
  operator typing. Recorded in `docs/out-of-scope/machine-profile.md`.

## [0.62.16] - 2026-09-28

### Changed

- **`audit-skill-visibility`'s `--installed` shell fixture host-skips on Git Bash**
  ([#3683](https://github.com/melodic-software/claude-code-plugins/issues/3683)). After the
  Python unit tests pass, the contract that a two-scope install collapses to one plugin
  prints a counted `SKIP (host: ...)` and exits 0 whenever `cygpath` rewrites a POSIX mktemp
  path. No Windows run showed that rewrite to be the cause. Linux CI is unchanged.

## [0.62.15] - 2026-09-28

### Changed

- **`audit-performance` composes `/doctor` after the capture, not before**
  ([#3533](https://github.com/melodic-software/claude-code-plugins/issues/3533)). The overlap
  verdict stays `complementary`. A Scope-boundary row and a Reading-the-report line name the
  transcript half this engine never reads. No description change.

## [0.62.14] - 2026-09-28

### Fixed

- **`hook-failure-audit` no longer exits 1 with empty stderr** ([#3713](https://github.com/melodic-software/claude-code-plugins/issues/3713)). An advisory Stop hook that dies of a hard error (unbound variable, a sourced library `exit`) used to leave Claude Code a `hook_non_blocking_error` with no hook text. An EXIT trap now writes one stderr line (`claude-ops hook-failure-audit: did not run (status N); fail-open`) and exits 0. Chosen status is 0 only; the kill switch still returns before the trap is installed. The injected-abort case feeds stdin from a file so a closed pipe cannot turn `pipefail` into SIGPIPE 141 (#4458).

## [0.62.12] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** Six of the nine listed skills
  ran over 500, and two of them over the 1,024-codepoint spec maximum. Each now leads with its use
  case, keeps its quoted trigger phrases, and names its nearest sibling. What the bodies already
  carry is cut: the suspect list, the component enumeration, and the "not for" lists.
  `check-listing-budget.sh plugins/claude-ops/skills` goes from 7,839 to 4,204 characters.
  `audit-install-state` and `audit-skill-visibility` keep their baked native references in the
  convention's gate-and-split form, and `audit-skill-visibility`'s now leads the description.
  `audit-performance` and `audit-skill-visibility` leave
  `scripts/skill-description-cap-baseline.txt`. No skill is renamed or merged.
- The native-surfaces store's `/skill-doctor` evidence line names the front-loaded routing clause
  where it named a Not-for clause, and `docs/native-surfaces.md` is regenerated.

## [0.62.11] - 2026-09-28

### Changed

- hook-utils.sh: `hook::shell_c_operand` reads a `wsl` / `wsl.exe` command word as a child shell. It hands back the command line wsl runs inside the Linux distribution (`hook::wsl_operand`), read the way wsl's own `WslClient.cpp` reads it: for the default shell, the remaining words rebuilt with the MSVCRT quoting Git Bash uses for a Windows command line; after `-e`, `--exec` or `--shell-type none`, re-quoted argv. A leading distro GUID and `~` are stripped, and wsl's `-d`, `-u`, `--cd`, `--distribution-id`, `--shell-type` and `--parent-console` operands are stepped over. A hook that re-parses a `sh -c` operand now reads past a `wsl` prefix too ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)).

## [0.62.10] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output (#4651).

## [0.62.9] - 2026-09-27

### Changed

- **`audit-skill-visibility` re-verifies the `skillOverrides` exemption and routes inert
  entries.** The exemption is re-stamped against the skills page and Claude Code 2.1.283 on
  2026-09-27, with a recheck trigger on a release note saying plugin skills honor
  `skillOverrides`. The skill now says an entry naming a plugin skill never takes effect and that
  `claude-config:audit`, when installed, reports those entries (#4654).

## [0.62.7] - 2026-09-27

### Changed

- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

## [0.62.6] - 2026-09-27

### Changed

- **`lanes` and `observability` merge adjacent pre-compute probes.** `lanes` renders the
  `claude --version` and `command -v jq` probes on one line, and `observability` renders the
  `--hook-events` and `--pipeline --observed` calls of `probe-observability-state.sh` on one line.
  Each probe keeps its own fallback and labels its missing case; the git lines stay separate body
  calls.

## [0.62.5] - 2026-09-27

### Changed

- `audit-performance` names the no-execution route to per-hook Stop timings: the harness's `stop_hook_summary` transcript record carries a `hookInfos` array of `{"command", "durationMs"}`. The Gotchas entry "Never time a hook by running it" gives the operator a `jq` filter that extracts those records alone, labeled undocumented and unstable with a dated recheck trigger, and "Reading the report" item 2 points at it beside the warning against summing hook cost. The skill itself still reads no transcript.

## [0.62.4] - 2026-09-27

### Fixed

- `lane-launcher.sh` now launches every lane with `claude --bg -n <name> --permission-mode auto`. A machine whose Claude Code `defaultMode` is Manual previously started unattended lanes in Manual too, where they stalled at the first permission prompt. `restart-consumer.sh` relaunches through `lane-launcher.sh restart`, so it inherits the fix without its own change.

## [0.62.3] - 2026-09-26

### Changed

- The per-session event log no longer registers producer rows on `PreToolUse` and `PostToolUse`. Both fire on every tool call, so a disabled install paid one process creation per call for them; it now pays none. An enabled log loses its per-tool `PreToolUse` and `PostToolUse` lines and still records tool activity through `PostToolBatch` (one line per batch) and `PostToolUseFailure`. The generated registry marks both events excluded with that reason, and the log now covers 28 events.
- The `SessionEnd` retention row reads the `session_event_log_enabled` switch in shell form before it starts bash, so a disabled install starts no bash at session end. Behavior with the log on is unchanged.

## [0.62.2] - 2026-09-25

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

## [0.62.1] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.62.0] - 2026-09-24

### Added

- `/claude-ops:observability latency` (`scripts/hook-latency.sh`, `otel/hook-latency.sql`) reports hook latency per lane and hook event from `hook_execution_complete` in the OTEL store: p50/p95 against a p95 budget (defaults Stop 2000 ms; PostToolBatch, UserPromptSubmit and SubagentStop 1500 ms; judgment, derived from the hook-budget convention's 'after at S=80 ms' table) and a within-session slope flag for latency that grows across a session. It reads the hot store only and warns when the window reaches past the oldest hot fire. Flags `--days` (default 7), `--since`, `--budget EVENT=MS`, `--min-fires`, `--min-sessions`; exit 0 none flagged, 1 flagged, 2 cannot evaluate (#4443).

## [0.61.0] - 2026-09-24

### Removed

- `skill-usage.jsonl` rows no longer carry `sha` or `pr`. Their only reader, source-control's skill-evidence script, is removed. The branch read is one `git rev-parse --abbrev-ref HEAD` again, and the `git config --get branch.<name>.pr-number` spawn is gone, so the store write costs 3 git processes inside a work tree instead of 4.

## [0.60.2] - 2026-09-24

### Changed

- Hook registrations run `hooks/audit-event-emitter.sh`, `hooks/skill-usage-audit.sh`,
  `hooks/hook-failure-audit.sh` and `hooks/session-retention.sh` through `bash` with
  `"shell": "bash"`, the #4421 shape, so each fire no longer execs `/usr/bin/env` (the
  `#!/usr/bin/env bash` shebang) before bash. Hook behavior is unchanged (#4442).
- The session event log's opt-in rows run `exec bash` on `hooks/session-event-log.sh`, so an enabled
  fire no longer execs `/usr/bin/env` before bash; `scripts/gen-hook-event-registry.sh` generates
  the new rows.
- `hook-failure-audit.sh` reads its `hook_failure_audit_enabled` switch before it sources
  `hook-utils.sh`, so a disabled hook exits without parsing the library. Enabled behavior is
  unchanged.

## [0.60.1] - 2026-09-24

### Changed

- `hooks/hook-failure-audit.test.sh` and the README's `hook-failure-audit` section no longer say
  `docs/conventions/hook-budget/README.md` sets a 500 ms per-turn ceiling. That doc states each
  always-on hook's budget as k x S plus measured work (k = fewest spawns, S = one no-op spawn's
  time). Prose only; the test and the hook are
  unchanged.

## [0.60.0] - 2026-09-24

### Fixed

- **`plugins` no longer reports a `directory` marketplace as `current` while its checkout is
  behind upstream.** `claude plugin marketplace update` on a `directory` source validates the
  directory as it is and fetches nothing, so the catalog is only as fresh as that checkout. For a
  `directory` source, `sync-run.sh` now reads the checkout's branch, upstream, ahead/behind counts
  as of its last fetch, and whether tracked files are modified, into the digest's new
  `source_checkout` field. It never fetches, pulls, or writes (`git --no-optional-locks`). The
  report adds a `source:` row under the `Marketplace:` line, reads
  `source checkout behind <upstream>` instead of `current` when the checkout is behind, and adds an
  `Action needed` bullet naming `git -C '<path>' pull --ff-only` and `/claude-ops:plugins sync <marketplace>`. A path that is not a git work
  tree, a branch with no upstream, and a detached HEAD each render as "freshness not checked".
  Other source kinds carry `source_checkout: null` and render as before (#4456).

### Added

- **`plugins` accepts `update` as an alias for `sync`.**

## [0.59.4] - 2026-09-24

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.59.3] - 2026-09-23

### Changed

- **`hook-failure-audit` reads only the bytes appended since the last Stop.** The per-session cursor
  now holds a byte offset (`b<offset>`) instead of a line count, and the warm path reads past it
  with one `tail -c +N` instead of `mapfile -s`, which read and discarded every earlier line. A
  warm Stop on a 10 MB transcript drops from a 15.5 s p50 (past the hook's 10 s timeout) to under
  0.2 s, independent of transcript size, at the cost of one `tail` process per Stop. Two bytes
  before the offset are read as an anchor, so a transcript that shrank or was replaced resets to
  the cold scan; a partial final line is scanned but not counted; a line-count cursor from an
  earlier version reads as malformed and takes the cold scan once, without re-warning.

### Fixed

- **`hook-failure-audit` no longer drops the completed-non-zero sentence under a CRLF jq.** A
  Windows jq build ends its `@tsv` line with a carriage return, which made the last class flag read
  `true\r` and skipped the sentence for a hook that ran and exited non-zero.

## [0.59.2] - 2026-09-23

### Changed

- **`changelog` states the P2 rule plainly.** "For P2 items: do NOT skip" becomes "List every P2
  item as ..."; the capitalized emphasis carried no reason and over-applies on current models.

## [0.59.1] - 2026-09-23

### Fixed

- **`audit-skill-visibility --installed` no longer counts never-enabled plugins as enabled.** An installed plugin that no `enabledPlugins` scope names now resolves to the new reachability value `not-enabled` (cause `plugin-never-enabled`, remedy `claude plugin enable <plugin>@<marketplace>`, with the real id filled in only when it is a plain `name@marketplace`), its skills are exempt from the listing contest, and the Markdown counts them on their own line without recommending a fix, naming any settings scope other than the flag scope that could not be read and might enable them. `defaultEnabled` no longer decides an absent key: a fixture probe of `claude plugin list --json` on Claude Code 2.1.280 reported every such plugin disabled, including ones whose marketplace entry or `plugin.json` set `defaultEnabled: true`, although the settings and plugins references state the opposite. The `default`, `default: marketplace entry defaultEnabled`, and `default: plugin.json defaultEnabled` evidence labels are gone, a plugin set `false` still reads `hidden` with its scope file as evidence, and a skill whose plugin does not load is classified by that before its frontmatter. JSON `schema_version` is 1.3.0.

## [0.59.0]

### Added

- Every `skill-usage.jsonl` row written inside a git work tree carries `sha`, the 40-hex commit HEAD pointed at when the Skill call returned, so a reader can join a row to the commit the skill ran against instead of guessing from the timestamp. Outside a work tree, and on an unborn HEAD, the field is absent rather than empty and `branch` keeps the `unknown` it carried before. The SHA and the branch come from one `git rev-parse HEAD --abbrev-ref HEAD` spawn, the same count as the branch read it replaces: `--abbrev-ref` applies only to the arguments after it, so line 1 is the SHA and line 2 the branch, where the reverse order prints the branch twice.
- A row also carries `pr`, the pull-request number, when `branch.<name>.pr-number` is set in git config for the checked-out branch. One added `git config` spawn per row inside a work tree; a branch with no pull request writes no field. Both fields are additive: the three readers of the store (`audit_skill_visibility.py`, `skill-pair-cooccurrence.sh`, and the observability pruner) name the keys they read and pass or ignore the rest.

## [0.58.0] - 2026-09-23

### Added

- **`known-issues` `quality`:** before blaming the model, check for a flag fallback. The action
  explains that a flagged request re-runs on an older model with a transcript notice, and how to
  recover (`/model`, the "Switch models when a message is flagged" setting, `/feedback`).

### Changed

- **`changelog` apply:** once the plan is approved, implementation and verification run without
  stopping, with a stated finish line and stop conditions; the final report leads with what waits
  on the user.

## [0.57.5] - 2026-09-22

### Fixed

- `audit-performance`'s known-performance-issues reference, section "The host-level floor: a
  kernel Token-object leak", no longer tells the operator to capture the pool tag with
  `poolmon -b`. Every documented poolmon switch is slash-prefixed; the step now names
  `/g [PoolTagFile]` for the `Mapped_Driver` column, `/i` for tag filtering, and the `p` and `b`
  run-time keys, and makes "sample the `WC*` tags alongside `Toke`" the first attribution move.

### Changed

- The same section no longer asserts a continuous, impersonation-shaped minter, and no longer
  offers the ASUS raw-I/O drivers as the fitting profile. A per-binary spawn census on the
  reference host found the leak tracks process creation (bash and pwsh mint, cmd and python do
  not) and that an idle host leaks about nothing, which is what clears those drivers; they are
  kept only as cleared by falsification. The per-package pwsh ordering is stated as NOT
  established, and swapping PowerShell packages is explicitly not a recommendation.
- The three public attributions for the signature are now presented with their provenance rather
  than as fact: a Microsoft maintainer's host-NTFS statement on `microsoft/WSL#40804` (which
  measures `NtFC`), a non-maintainer's `wcifs.sys` contest in that thread with supporting numbers
  on `anthropics/claude-code#91265` (a Claude Desktop host), and `bentoner`'s
  `win32kfull!CForegroundLaunch::_CheckAllowForeground` trace on one machine. Each carries a
  four-part verification record with an observable recheck trigger.
- The attribution runbook now leads with the capture a reboot destroys (the poolmon pool-tag
  snapshot, sampling the `WC*` tags alongside `Toke`), then orders the rest by cost. An unelevated
  foreground-lock check (read the live timeout via `SPI_GETFOREGROUNDLOCKTIMEOUT`, spawn loop with
  a census before and after at the current value and at 0, original restored, with the write-up's
  error-87 precondition and its settled-delta protocol stated) is ranked before the elevated
  service arms and labeled as one machine's trace pending a second host. Four service arms run on
  2026-09-18 are recorded as NO CANDIDATE, with the note that only two of them appear in the
  candidate list. The wcifs branch defers to a per-host `fltmc filters` lookup instead of
  restating a loader list, naming Cowork's VM, WSL2, Docker Desktop and Windows Sandbox as
  suspects to check rather than as verified loaders, and an absent filter clears that branch
  outright. The elevated arm samples under a fixed spawn load rather than at rest, because the
  section's own result is that an idle host leaks about nothing.

## [0.57.4] - 2026-09-22

### Changed

- The morning brief's default queue label is the bare `needs-triage` floor.

## [0.57.3] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.57.2]

### Fixed

- The session-event-log guard no longer drops a line when many hooks heal one fresh `.gitignore` together. `slog_guard_ok` creates the guard with an exclusive noclobber open, so one writer cannot truncate a sibling's file. A sample that sees no line and then finds the file non-empty reads it again; those bytes are `*`. An operator comment or any other non-`*` line is still refused. An empty file gets `*\n` appended. The parallel test writes its payload to a temp file and redirects that file to the hook, so the hook's idle stdin read no longer races the pipe.

## [0.57.0]

### Added

- audit-performance names the shell Claude Code wraps a shell-form hook command in. `invocation_shape` gains `shell-form-hook-names-a-second-shell`, which fires when a hook or statusline command with no `args` spells a shell in command position: upstream documents that the `command` string is passed to a shell before its first word runs, so such a command puts at least two shells in the chain, and the previous `shell_hits >= 2` rule could see only the one the string spelled. Command position is token 0, a token whose predecessor is `exec`, `env`, `sudo`, `nohup`, `command`, `|`, `||`, `&&`, or `;`, or a token after `-c` whose own predecessor is a shell, which keeps `node run.js cmd`, `make sh`, `grep -c sh file.txt` and `tar -c sh` out of the finding. The operators count whether or not whitespace surrounds them, since the command-position test tokenizes its own copy of the string with operator runs padded apart; the two legacy findings read the unpadded token list and are unchanged on every input. The rule is a floor and the note beside it says so: a shell reached through a subshell (`$(bash x.sh)` or a backquoted one) or through a runner taking arguments of its own first (`timeout 5 bash x.sh`) is a known miss. The command-position rule honors quotes, so a quoted executable containing spaces (`"C:/Program Files/PowerShell/7/pwsh.exe" -File hook.ps1`) stays one token and is recognized, and a shell operator inside a quoted argument (`grep -e 'a|sh' f`) is not read as a delimiter. It walks the string once tracking the active quote character and maps a space, `;`, `|` and `&` inside a quoted run to sentinel characters, then pads the operator runs and splits as before; the predecessor test reads the unrestored token, so a quoted lone `"|"` cannot grant command position either. The two existing findings keep their names, their meaning, their place ahead of the new one, and their own naive quote-flattened token list, so they are byte-identical on every input.
- A hook row that spells an explicit `"args": []` is exec form, not shell form. `flatten_hook_block` now records the `args` KEY's presence as `exec_form` beside the normalized list, and `invocation_shape` reads that field when it is there, falling back to the list's truthiness when it is not. The previous rule tested the normalized list, which cannot tell an absent `args` from an explicit empty one, and reported a wrapping shell that upstream says is not there; `scripts/check-hook-exec-form.test.sh` has always held that an empty args array is still exec form. The statusline passes no such field on purpose: statusline.md documents a command string run in a shell and no exec form at all, so `bash line.sh` in `statusLine` still reports the finding.
- `fan_out.shell_resolution` reports which bash a shell-form command would be handed to on Windows: `CLAUDE_CODE_GIT_BASH_PATH`, its source (settings.json `env`, then the engine's own environment), whether the path exists, whether Claude Code accepts the filename, and whether it resolves to Git's `bin` launcher or to `usr/bin/bash.exe`. A rejected filename and a path that does not exist get the same documented fallback, and both are reported, so a resolution the harness will never use is not presented as one it will. Unset, the block reports the documented two-step search rather than performing it, and says so as a Windows statement, because `fan_out` ships the block on every platform. Its note cites the settings reference for why `env` outranks the process environment, says that only the install-root `settings.json` is read so a project or local `env` that outranks it is unseen, and bounds the answer to rows the harness wraps with bash: a hook whose own `shell` field is `"powershell"`, or a Windows host with no Git Bash, has PowerShell wrap that row instead. Read-only throughout: a settings read, an environment read, and one stat, with no new subprocess and neither binary spawned.
- SKILL.md and reference/known-performance-issues.md state that an empty `invocation_shape_findings` is not a clean bill of health, since every shell-form command runs inside the harness's shell whether or not it names another, and both route the reader to `shell_resolution`. The `Never execute` section names the new block. The Git for Windows launcher re-exec stays a one-host observation carrying its provenance, never a count the engine asserts.

## [0.56.17]

### Changed

- hook-failure-audit.sh audits only the transcript lines appended since the last Stop, keyed on a per-session cursor kept beside the warning marker. A turn with no new failure record now creates no process at all: measured by job-object accounting on Windows Git Bash at 3 process creations against a 3-creation harness floor (`bash -c`, `env`, `bash`), where it previously took 10. The count is the record because wall clock on that host drifts several-fold within an hour; across two runs the same turn measured 0.36-1.38 s before against 0.23-0.36 s after. The first Stop of a session keeps the tail cap and costs one `wc -lc`, which answers both the byte count the cap decision needs and the line count the cursor starts from, for 5 creations against 10, or 7 on the one session that first creates the data directory. The payload fields now ride on `hook::buffer_stdin_to`, which fuses the library's validation probe into the field read and answers both from the builtin parser. A turn that DOES carry a failure record reports exactly what it reported before, byte for byte. A cursor that is missing, malformed, pruned, ahead of a shortened transcript, or recorded against a different transcript_path rescans from the start, and rescanning cannot re-warn because the marker still decides that.
- The cursor line count is now accepted only as a canonical decimal (no leading zero, at most 15 digits); a value like `08` used to pass the old `^[0-9]+$` check and then fail bash's octal-reading `((...))` arithmetic, printing shell diagnostics on Stop instead of running either scan path.

## [0.56.16]

### Changed

- The 30 generated session-event-log rows are shell form and read the kill switch themselves (`[ "$CLAUDE_PLUGIN_OPTION_SESSION_EVENT_LOG_ENABLED" = true ] || exit 0; exec "${CLAUDE_PLUGIN_ROOT}"/hooks/session-event-log.sh`), so a disabled logger spawns no chain. Measured on Windows Git Bash with a job-object process census (n=5): switched off, 1 process creation per event instead of 3 (median wall 41 ms against 107 ms), which is the 9 to 12 creations a Bash tool call charged to this hook down to 3 to 4; switched on, unchanged at 3 creations (median 117 ms) since the row execs the script. `scripts/gen-hook-event-registry.sh` owns the row template and `--check` still re-derives every row from the committed registry. The script keeps its own line-41 switch for a direct invocation. Residual: a shell-form row still costs the one shell Claude Code runs the command in, because hooks.json cannot read a plugin option: `if` takes a single permission rule and is evaluated only on tool events, and the option reaches a hook only as an environment variable.
- Every generated row, the 30 producers and the SessionEnd retention row, pins `"shell": "bash"`. The Hooks reference documents that field as "Defaults to `bash`, or to `powershell` on Windows when Git Bash isn't installed" (https://code.claude.com/docs/en/hooks.md, the `shell` field, verified 2026-09-15), and under PowerShell the row's `[ ... ]`, `$VAR` and `exec` all error, so an unpinned row would error on every fire on such a host instead of gating. The sibling markdown-format and disk-hygiene hook configs pin the same field.

## [0.56.15]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.56.14]

### Changed

- The plugins skill records the `--all` + `install_new: all` mass install. gotchas.md gains a section on why that combination installs every plugin in every known catalog, why the downgrade guard and `audit` both miss it, the `claude --bare` requirement for the revert, and the revert recipe. SKILL.md's marketplace-resolution list now warns that `all` multiplies the install policy across catalogs, and its `install_new` section requires a counted human confirmation before that combination runs. Documentation only; no script, output, or exit code changes.

## [0.56.13]

### Changed

- inventory.py and overlap.py read plugin registration shapes through one lib helper instead of two private copies, and overlap.py validates native and component rows through shared helpers with the original messages and order. Envelopes and exit codes are unchanged.

## [0.56.12]

### Changed

- The three plugins-skill scripts source one jq-capture library for their jq_to and json_string_to helpers instead of carrying private copies. sync-run keeps its three sidecar-row restores spelled out, since a shared array appender would need a bash 4.3 nameref that the stock bash 3.2 on macOS lacks. Output and exit codes are unchanged.

## [0.56.11]

### Changed

- The claude-ops test wrappers share one plugin-level Python-floor probe library for the floor parse, interpreter discovery, and floor test, keeping each wrapper's own skip and error messages.

## [0.56.10]

### Changed

- plugins skill: sync-run.sh reads fleet state at five steps through one helper, encodes string arrays and installs each plugin through shared helpers, and initializes its per-marketplace accumulators through the existing reset function; cache-content-check.sh walks cache roots through one find invocation; fleet-state.sh and normalize-enabled-plugins.sh drop a duplicate initialization and an unreachable guard. Same digests, same output.

## [0.56.9]

### Changed

- audit-skill-visibility: audit_skill_visibility.py builds its unreadable-lib and settings-stub records through shared helpers, reuses listing_overflows and one budget prefix in the renderer, and folds three conditionals; skill-pair-cooccurrence.sh checks value flags through one helper; the suites share their fixture and fleet builders. Output byte-identical.

## [0.56.8]

### Changed

- lanes skill: lane-launcher.sh derives absolute-or-anchored paths through one path_under helper, machine-behavior.sh checks value flags through one helper, probe-lane-config.sh folds a never-looping argument loop and its repo-root fallback, restart-consumer.sh composes the ledger path from its existing helpers, and telemetry-upsert.sh spells two inverted glob tests as conditionals. No behavior change.

## [0.56.7]

### Changed

- observability skill: clean.sh validates both retention windows through one helper, probe-observability-state.sh folds its repo-root fallback and prune-pending line into single expressions, the prune filter inlines its prefix length, the collector lifecycle cleanup inverts one conditional, and the observability suite emits its hook-event fixture rows through one helper. No behavior change.

## [0.56.6]

### Changed

- hooks: hook-telemetry-sink.sh drops an unreachable exit-code default (mirrored into the repo-local sink), claude-ops-paths.sh and session-event-log.sh drop array re-initializations already made at declaration, and the emitter, failure-audit, event-log and retention suites use the shared sink wait, brace ranges and a single printf per fixture file. No behavior change.

## [0.56.5]

### Changed

- skill scripts: audit_performance.py names its ISO timestamp helper once, registry_manager.py shares its across-repos ambiguity error, overlap.py normalizes a malformed integrity block once, inventory.py and install_state.py drop unreachable guards and re-assignments, changelog-status.sh reuses the repo toplevel it already captured, morning-brief.sh collects PR numbers once, and the inventory and check-all suites share their imports and case runner. No behavior change.

## [0.56.4]

### Changed

- Refreshes this plugin's vendored copy of the shared check-retirements.sh helper from the canonical claude-config source after a behavior-preserving simplification: the dead top-level record field pre-initialization is gone (reset_record assigns every field before the first read), the unreachable length guards in strip_quotes are gone, and its test suite gained a shared fixture helper. Output, exit codes, and all 194 suite checks are unchanged.

## [0.56.3]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.56.2]

### Fixed

- **The user-configuration contract stamp in `skills/setup/SKILL.md` now carries a recheck trigger.** "Official contract (verified 2026-07-18)" named a basis and a date but no event that obliges re-deriving it, so it was a half-conforming record under the upstream-drift convention. It now fires on that section no longer stating that Claude Code prompts for `userConfig` values and stores non-sensitive ones in user settings, on the `#user-configuration` anchor ceasing to resolve, or on a release note changing how `pluginConfigs` entries in project and local settings are treated. No option, default, or containment rule changed.

## [0.56.1]

### Changed

- **`plugins`: three conditional blocks leave the hub for spokes.** The hub `SKILL.md` is loaded
  in full on every invocation, and three of its blocks mattered only on uncommon paths. The stale
  project records and cache content sections now live in `context/stale-records-cache-content.md`
  (read when `stale_project_records.total` or `cache_content.stale_content` is above 0); the
  `fleet-state.sh`, `cache-content-check.sh`, and `normalize-enabled-plugins.sh` invocation
  contracts live in `context/script-contracts.md` (read when a step misbehaves or a caller other
  than `sync-run.sh` invokes one); and the dated `userConfig` unset-key probe record, with the
  `pluginConfigs` payload shape and the probe recipe, lives in `context/scope-semantics.md`. Each
  block is replaced in the hub by a pointer naming its read condition, and both new spokes are in
  the reference index. The `Configured value` line and its reading rule stay in the hub, because a
  `userConfig` value substitutes only into content Claude Code renders and never into a file a
  spoke read returns; the hub now states that surface in the plugins reference's own words
  (`default` is "Value used when the user provides nothing"; values substitute in MCP and LSP
  server configs and hook commands, and non-sensitive values also in skill and agent content)
  instead of attributing an "is used if specified" sentence to the page. The Scope section is
  unchanged. `context/gotchas.md` and `context/scope-semantics.md` gain a Contents block, and no
  `context/*.md` file carries the dollar-brace `user_config` placeholder any more, so the
  spoke-substitution rule is grep-checkable. The hub goes from 450 lines and 31,215 bytes (about
  7,800 tokens at four characters a token) to 309 lines and 22,121 bytes (about 5,530 tokens),
  under the 500-line guidance either way and now under the 5,000-token companion figure too.

## [0.56.0]

### Added

- **`plugins`: `sync-run.sh` renders the Step 6 report itself; the model appends only the reload
  guidance.** Every run writes `<run_dir>/report.txt`, and `--render` prints it after the digest
  line, from a jq program (`scripts/render-report.jq`) over the digest, so `jq -r -f` reproduces
  the report from a run directory later. Every fixed section, conditional row, annotation and
  `Action needed` bullet is a function of digest fields: the three-way `autoUpdate` slot, the
  fixed `In-repo:` row in its three variants, `Updated:` with `(direction unknown)`,
  `Downgraded:`, `Catalog regression:`, `Installed:` with the policy-`all` recurrence clause,
  `Normalized:`, `Enabled:`, the `Divergences:` split led by this project's count when a root
  resolved, the self-update note, the stale project records and cache content sections, a
  `Timing:` row naming the marketplace total, its slowest step and the clock's resolution (a
  measurement with no threshold), and the bullets for install and enable gaps, failed CLI calls,
  user-scope orphans, reorder refusals, an unsorted project-scope map, withheld downgrades with
  both versions and the marketplace source as the likely cause, and every error. In `audit` mode
  every mutating line carries `would run:` and `Would withhold:` sits beside `Would update:`
  whether or not a downgrade was found, with `--allow-downgrade` named as ignored. Golden files
  under `scripts/fixtures/render/` pin eight shapes: a clean current fleet, a withheld downgrade,
  stale project records with a cache-content finding, an `ask` run stopped before install and its
  `--only-install` re-entry, an install that left userConfig options unset, an audit, and an
  `--all` run with a per-marketplace refresh failure (exit status still 0).
- **`plugins`: two `Action needed` sources become digest fields.** `installed_with_unset_user_config[]`
  (`{id, options_unset, required}`) is parsed at capture time from each install's own
  "userConfig option(s) not yet set" line, and `updated_with_monitors[]` (`{id, scope, monitors}`)
  counts the monitors each moved plugin's installed build declares, read from the record's cache
  directory in the post-sweep snapshot: inline under the manifest's `experimental.monitors` key,
  in the manifest file that key names, or in `monitors/monitors.json` at the plugin root. The
  render lists both under `Action needed`, the monitor bullet attributing "monitors require a
  session restart" to the plugins reference. The digest also carries top-level `cwd` (what the
  `In-repo:` row names when no project root resolved) and per-marketplace `catalog_source`.
- **`fleet-state.sh`: `installed[]` records carry `installPath` and the marketplace block carries
  `source`** (a string source as-is, an object source flattened to `<kind>:<locator>`), so a
  consumer can read an installed build's own manifest and name a marketplace's source without a
  second reader over the internal files.

### Changed

- **`plugins`: the hub's Scope section states two invariants.** For `sync` and `audit` the script
  computes every number and the model reports it (`converge` stays model-driven until it gains a
  script), and the skill never branches on the host to change its algorithm or its report, with
  `converge`'s destructive-tier autonomy abort and `fleet-state.sh`'s `$OSTYPE` path-form
  detection named as the two things that invariant does not cover. The hub's Report section is now
  a pointer to the render plus the one model-owned reload line, and the eval suite gains a case
  whose expected behavior is that the model pastes the render and restates none of its numbers.

## [0.55.0]

### Added

- **`plugins`: the sync digest carries per-step timings.** Every marketplace block gains a
  `timings` object: `pre_refresh_read`, `marketplace_update`, `in_repo_update`, `user_sweep`,
  `install_enable`, `cache_content_check`, `post_read`, and the marketplace's `total`, each seconds
  to three decimals, plus `resolution` naming the clock that produced them; the digest's top-level
  `timings.total` times the whole invocation. A step this invocation did not run (a predicted
  `audit` mutation, a policy stop before Step 4, an `--only-install` re-entry reusing the first
  pass's cache finding) reads `null`, never 0. The clock is a ladder resolved once per run:
  bash's `EPOCHREALTIME` (`microseconds`; bash 5.0 and later, per the GNU bash manual), else
  `date +%s.%N` accepted only when it prints digits, a dot, and digits (`nanoseconds`; `%N` is a
  GNU extension and an older `date` prints a literal `N`), else `date +%s` (`seconds`, the one
  form every `date` documents, and the real rung on macOS's bash 3.2). Stamps are kept as
  strings and subtracted in jq, with a `,` radix rewritten to `.` first, so every field is a
  JSON number; steps round down and totals round up so a total is never below the sum of its
  steps. Timings are a diagnostic measurement with no gate; the rendered report's `Timing:`
  row lands with the script-rendered report. `SYNC_RUN_NO_EPOCHREALTIME=1` is the test seam
  that forces the `date` rungs, since a child bash recreates the variable at startup.

## [0.54.4]

### Fixed

- **`plugins`: the sync digest carries a marketplace's `autoUpdate: false` as `false`, not
  `null`.** `sync-run.sh` built the digest's `auto_update` field with jq's alternative operator,
  which treats `false` the same as absent, so a marketplace with autoUpdate off reached the
  digest as `null`, the value reserved for "no fleet-state snapshot existed". The field is now
  read directly (`fleet-state.sh` already normalizes it to a JSON boolean), and the Report
  template renders the slot three ways: `on`, `off`, and `unreadable` for `null`, so a missing
  snapshot is never reported as off.

## [0.54.3]

### Fixed

- **`plugins`: the process-budget probes in `cache-content-check.test.sh` and
  `fleet-state.test.sh` measure a real count as root.** Both suites traced the script under
  test with `bash -x` and a pid-stamped `PS4` passed through the environment. Bash 4.4 and
  later rebind an euid-0 shell's `PS4` to a bare plus sign at startup, before any startup file runs
  (CVE-2016-7543), so in a root container such as Claude Code on the web the stamp never
  reached the traced shell and `count_creations` returned -1: `cache-content-check.test.sh`
  failed its fail-closed floor (2 of 26 cases), and `fleet-state.test.sh`, which had no floor,
  passed every ceiling vacuously. The stamp now travels through a `BASH_ENV` startup file
  the case directory holds, which lands after the rebind, and `fleet-state.test.sh` gains the
  same floor its sibling has, so a probe that counts nothing fails naming the probe. The
  ceilings themselves are unchanged. Measured in the web container as uid 0: 12 creations for
  a one-install cache check, 11 for a `--marketplace` fleet report.

## [0.54.2]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.54.1]

### Changed

- **`audit-install-state`, `audit-skill-visibility`: description prose no longer addresses the reader, except for the presence-gate token.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. The one clause kept as it was is the native-surface presence gate ("resolves in your session"): the native-overlap registry self-check matches that literal token against every baked row, so the two descriptions keep it until the token itself is changed fleet-wide. Quoted trigger phrases are unchanged.

## [0.54.0]

### Added

- **`inventory.py` reads a bytecode-fragmented bundle.** Region rule: from the first bundle marker
  to end of file, every printable run of at least 256 bytes, joined with newlines, in one regex
  pass; `sources.binary` records `runs`, `joined_bytes`, `region_rule`, `runs_below_floor`
  (registration tokens sitting under the floor, counted rather than lost, and degrading the
  bundled-skill lane when positive), and `elapsed_seconds`. A build with no marker keeps the
  largest-run fallback.
- **Three registrar discovery routes.** The CJS getter, then the ESM export list
  (`<ident> as registerBundledSkill`), then the canary registration; `bundled_skill_notes` records
  `registrar_route`. The registrar-shaped-export advisory sees both export shapes, and the known
  set gains `registerDesignCanvasSkill` and `registerWorkflowAuthoringSkill`.
- **Computed names resolve by locality.** A hoisted constant resolves to its nearest preceding
  binding, never a farther one, so an unrelated module's binding of the same identifier cannot
  shadow the real one; a single-character identifier is trusted only within a locality window; a
  loop or template-literal registration is a `dynamic_roster` note, not an unresolved name; a call
  whose object carries no `name:` is another module's function and is counted apart.
- **Per-registration invocation fields.** `user_invocable`, `disable_model_invocation`,
  `terminal_oriented`, and `survives_kill_switch` when present; a function-valued field reads as
  true with the key listed under `flag_driven`.
- **Same-name registrations are both kept.** Two distinct bundled registrations sharing a name are
  a list under that name with `collision: true` and are named in `bundled_skill_notes.collisions`;
  `registrations_of(entry)` reads either shape.
- **Integrity per lane.** `integrity.lanes` carries `builtin_commands`, `bundled_skills`, and
  `plugin_backed`, each with its own status, problems, and advisories; the top-level status is the
  worst lane, and top-level `broken` means every lane is broken or the binary is unreadable, so one
  broken lane is a named `degraded` rather than a run with no counts. `plugin_backed` gains a canary
  (`security-review`). Exit mappings are unchanged in both `inventory.py --self-check` (which now
  prints each lane) and `overlap.py detect`.
- **`overlap.py detect` reads the lanes.** The candidate report carries per-lane floors (a lane's
  counts are totals only when the lane is ok and no run-wide advisory such as an unvalidated CLI
  version stands; a lane-attributed advisory degrades only its own lane), and every
  candidate carries `re_derivable`: false when the lane its seeded or observed class maps to is
  broken (both directions on a class collision), null for session-provided and marketplace classes,
  which have no lane. A name collision lists every registration with its invocation mode. An
  inventory without `lanes` keeps the previous reading.
- **`overlap.py self-check` flags a presence-gated native mention without the gate token.** A
  description that names a native surface by class and kind inside a `when`, `where`, or `if`
  clause with an availability word, and carries no gate token in that clause, is an advisory (exit
  3) naming the row to add or the token to use. Judged per clause, so a gated marketplace clause
  never excuses an ungated native clause beside it.
- **`--upstream-sha` repeats.** One value per upstream repository the store cites; a recorded
  commit matches when any provided value matches it.
- **Seeded pairs** gain `doctor` and `skill-doctor` against `claude-ops:audit-skill-visibility`.

### Changed

- `VALIDATED_AGAINST` is `2.1.263`, validated on the Linux ELF build in a container; the PE
  container path is covered by a byte-layout fixture, not a Windows run.
- The audit-native-overlap description is under the 1,024-character Skills API cap: the same
  claims and every trigger phrase, in fewer words.
- The inventory skill's integrity table, the audit-native-overlap detection posture, and
  `reference/extraction.md` describe the lanes, the region rule, the locality rule, and the
  collision list; the inventory eval for degraded counts names dynamic rosters and lane statuses.

## [0.53.0]

### Added

- **`audit-skill-visibility` Markdown names what it counts and points at the fix.** The
  Reachability section tables misconfigured skills with their cause and states each cause's
  remedy once; the Listing budget section, whenever a row overflows, tables the ten longest
  competing descriptions ranked by source length beside the capped charge the listing counts,
  labeled as length and never as a starvation ranking, so it renders the same in an unscored
  run; and a closing Next actions section names only the fixes the run's findings support,
  pointing at the budget control the run's provenance says is effective (the env override, a
  managed-policy file, or the settings file that set the fraction) rather than always at the
  fraction. Every table caps at ten rows and counts the rest. JSON schema 1.2.0, additive:
  each listing row carries `description_chars`, the uncapped source length, beside the capped
  `demand_chars`.

## [0.52.0]

### Added

- **audit-performance: `fan_out.hooks.by_matcher`, one row per (event, matcher) carrying row
  count, distinct command count, if-gated row count, and sources.** A bucket count cannot tell
  many unconditional handlers from one dispatcher replicated once per extension behind an `if`
  gate, and those two fleets cost very differently per tool call. `per_tool_call` keeps `count`
  as the registered-row ceiling and gains `if_gated_rows` and `distinct_commands` beside it, so
  the ceiling and its composition are both readable without inferring either.
- **audit-performance: `fan_out.hooks.projection`, what one tool call actually spawns.** A row
  per (event, tool, file kind) over a fixed baseline file-kind set (`.md`, `.py`, `.sh`, `.ts`,
  `.json`, `other`) plus every extension a classified `if` gate names, reported as
  `discovered_file_kinds`, for `Write`, `Edit`, and `NotebookEdit`, plus a tool-only row for
  `Bash`, each carrying `fires`, `distinct_commands`, and `fire_always_unclassified`. Matcher
  evaluation follows the documented character-class rule (`*`, empty, or absent matches all; a
  matcher of letters, digits, `_`, `-`, spaces, `,`, and `|` is an exact name or alternation
  list; anything else is an unanchored regex, so `Edit.*` also selects `NotebookEdit`), with the
  report stating that Python's `re.search` stands in for `RegExp.prototype.test`; a regex
  Python cannot compile counts as selecting every tool and is listed in `unclassified_rows`
  with the compile error, never as selecting nothing. The projection
  is pure: it reads the flattened hook records and touches no filesystem and no subprocess, and
  `spawn_cost`, `statusline`, `config_liveness`, and `concurrency_ceilings` are unchanged.
- **audit-performance: `fan_out.hooks.unclassified_rows` and `if_on_non_tool_event`.** The
  engine decides exactly one `if` shape, `Edit(*.<ext>)`; every other shape (`Bash(...)`,
  `PowerShell(...)`, `Write(...)`, a directory anchor, a `**` glob, a brace list) is counted as
  firing and listed with `{event, matcher, source, if, reason}`, so an unmodelled gate inflates
  the projection where an operator can see it rather than hiding a spawn. An `if` on any
  non-tool event is reported separately and counted as NEVER firing, which is what the docs say
  it does. `fan_out.hooks.notes` states the two limits the projection cannot model, an `if`
  matching only under its anchor and cross-settings-file dedup, alongside the standing note that
  parallel hook cost is never a sum.
- **audit-performance: the reference doc carries the matcher rule and a four-part drift record**
  for the premise that an `Edit(*.<ext>)` gate covers `Write`, `Edit`, and `NotebookEdit`,
  assembled from the hooks reference, the permissions reference, CHANGELOG 2.1.176, and this
  repository's own hook-budget convention, with the recheck trigger that would retire the
  assembly.

### Changed

- **audit-performance: `PER_TOOL_CALL_EVENTS` widens to the five events that accept `if`.**
  `PostToolUseFailure`, `PermissionRequest`, and `PermissionDenied` join `PreToolUse` and
  `PostToolUse`, because those five are exactly the events on which a tool call is what fires a
  hook. Handlers on the three added events previously landed in `other` and were invisible as
  per-tool-call cost. **`fan_out.hooks.per_tool_call.count` therefore rises on any fleet that
  registers handlers on them, and `other.count` falls by the same amount.** The number is not a
  regression and the fleet did not change; the earlier count was short.

## [0.51.0]

### Fixed

- **`audit-skill-visibility` derives the listing budget from the effective settings and a
  model band instead of hardcoded defaults.** The report read `skillListingBudgetFraction`
  and `skillListingMaxDescChars` from nowhere and assumed a 200k window at 4 bytes per token,
  so a repository that tunes the fraction saw an overflow that did not exist. The script now
  merges both keys across the user, project, local, and managed scopes (the `--settings`
  flag scope is reported as unread, never absent), enumerates managed policy only through the
  vendored `lib/managed-scope.sh`, honors `CLAUDE_CODE_DISABLE_1M_CONTEXT` and
  `CLAUDE_CODE_MAX_CONTEXT_TOKENS` from the process environment, and reports a
  window x bytes-per-token band when nothing pins the model. `--budget-fraction`,
  `--max-desc-chars`, and `--bytes-per-token` join `--context-window`, whose silent 200k
  default is gone. JSON schema 1.1.0, additive.
- **`audit-skill-visibility` withholds per-skill starvation verdicts when every usage score is
  zero.** With no observed usage the product's stable sort keeps catalog order, so "which
  skills are starved" is a tie, not a ranking. The overflow arithmetic and the cannot-fit
  count stay; the per-skill claim moves to the `withheld` section with its reason.
- **`audit-skill-visibility` determines reachability in a live run.** `--installed` now reads
  `enabledPlugins` through the same settings merge and marks a disabled plugin's skills
  `hidden` with the scope file as evidence; `--plugins-root` says a checkout is not an install
  instead of reporting every row `unknown`. The `skillOverrides` path is removed: plugin
  skills are governed by `enabledPlugins`, and `skillOverrides` never applies to them, so the
  description no longer names it as a way a plugin skill loses visibility.

- **`audit-skill-visibility` honors `defaultEnabled` and keeps disabled plugins out of the listing
  contest.** A plugin with no `enabledPlugins` entry anywhere falls back to the marketplace entry's
  `defaultEnabled`, then the plugin's own `plugin.json` field, then enabled, with the source named as
  evidence. A disabled plugin's skills are `exempt-hidden`: the product never loads them, so they
  spend no budget and carry no starvation verdict.

### Added

- `lib/managed-scope.sh`, vendored from `claude-config` through `scripts/sync-managed-scope.sh`.

## [0.50.0]

### Added

- **audit-performance: `operator_context`, the paragraph only a human at the machine can
  supply, carried in the report instead of asked for beside it.** A repeatable `--note TEXT`
  attaches one fact per flag (what was slow, how many terminals were open, what the session was
  doing, what Task Manager showed) and `--note-source` declares who supplied them. A run with
  none records `status: absent` with an empty list, because a silent gap reads like a clean bill
  of health. The block states that the engine cannot verify the declared origin.
- **audit-performance: the CLI probe reports WHICH `claude` it measured.** `cli` carries
  `probe_path`, `resolved_path`, the statement that the search ran over the engine process PATH
  rather than the operator's login shell, a `layout` of `documented-native`, `legacy-local-npm`,
  or `unclassified`, and every `claude` found on PATH. Two findings name the ambiguity a bare
  version claim hides: `cli-probe-project-local` when the resolved binary sits under the
  containment base (the project directory when one is passed, else the working directory, both
  reported) or inside a `node_modules` tree, and `cli-multiple-on-path` when more than one
  install answers to the name. Both route to `claude doctor`, the first-party authority; the
  engine observes and never adjudicates an install. `version`, `exe`, `seconds`, and
  `slow_version_probe` keep their meanings.
- **audit-performance: a second read allowlist, `PROC_TEXT_READS`, enforced in
  `read_proc_text`.** On Linux the engine reads `/proc/<pid>/status` and `/proc/<pid>/stat`,
  kernel-generated text with no user content, and the reader raises on any other name the way
  `read_json` does, so SKILL.md's claim that the prose and the code cannot drift apart holds for
  both surfaces. `cmdline` is deliberately absent.

### Changed

- **audit-performance: `processes.population.most_active` excludes the kernel's own threads on
  Linux.** A row is dropped when every classified process behind its name carries `PF_KTHREAD`,
  read from the `Kthread:` line of `/proc/<pid>/status` where the kernel publishes one and
  otherwise from bit `0x00200000` of `/proc/<pid>/stat` field 9. Neither parent pid 2 nor an
  empty `cmdline` is consulted: the kernel reparents user-space helpers onto kthreadd, and a
  process can rewrite its own argument region. Classification walks the ranked rows until ten
  non-kernel rows are kept, stops at `kernel_thread_read_cap` processes, and keeps any row it
  leaves partially examined; the report carries `kernel_threads_excluded` and
  `kernel_thread_reads`, and off Linux the count is null with the reason. An unclassifiable
  process counts as user-space, so the failure mode is an investigable false alarm rather than a
  hidden user-space leak.
- **audit-performance: a name absent from the first population sample reads `appeared`, not
  `accumulating`.** The accumulation verdict now requires a non-empty first sample, so one
  arrival of a name nothing was running seconds earlier stops being written up as a leak.
- **audit-performance: `orphan_attribution.candidate_names` carries a platform note.** The set
  is unchanged and stays platform-agnostic: executable-suffixed names are inert on POSIX process
  tables and are retained for WSL interop processes, which is the hybrid host the orphan probe
  exists for.
- **`known-performance-issues.md` gains the kernel-thread identification mechanism** with its
  four-part drift record, and a gotcha on the probed binary not being the operator's daily
  `claude`.

## [0.49.0]

### Added

- **audit-install-state: a cloud-session tree is labeled, never graded as the operator's
  machine.** The report opens with an `environment` block: `tree_verdict` (`remote` / `local` /
  `indeterminate`) rests on tree signals (`launcher-settings.json`, `environment-manager/`,
  `plugins/synced/`, root-level hook scripts as corroboration), while the documented
  `CLAUDE_CODE_REMOTE` variable is reported as session context because `--root` can point at any
  tree. Label only; no staleness verdict depends on it. Report schema is `claude-install-state/2`
  and the evidence vocabulary gains `documented` and `observed-undocumented` as closed values.
- **audit-install-state: the JSON answers "why is my install so big".** `largest_subtrees`
  ranks directories by measured bytes under every rolled-up entry, collapsing pass-through
  prefixes, and `node_modules` sums the bytes the product installed into the plugin cache with the
  upstream basis in its `why`. The header records `engine_version` and the exact `invocation`.
- **audit-install-state: `.in_use/<pid>` markers are a PID scheme.** One row per PID with a count
  and a bounded path list replaces one row per marker; a PID that is the auditing process or an
  ancestor is marked `self_held`. The ancestry walk reads `/proc` on Linux, one `ps` listing on
  macOS and other POSIX hosts, and one Win32_Process listing on Windows; `self_pids_walk` names
  which, and `parent-only` says the launching session was not seen. The unknown-name sample groups
  by shape with a per-directory histogram, so one repeated schema file cannot fill it.
- **audit-install-state: only the cache's version directories count as product-installed
  `node_modules`.** A `node_modules` under a marketplace checkout or a plugin data directory is
  measured in `elsewhere_under_plugins` and attributed to nobody. A sentinel's `content_read` is
  true only when its bytes were actually opened, never for an absent file.

### Changed

- **audit-install-state: entries name what the engine read by content.** `content_read` and
  `content_read_paths` sit on the entry rows for `settings.json`, `.last-cleanup` and
  `plugins/.last_inuse_sweep`; surfaces are unchanged. The two sentinels are reported under
  `sentinels` as `observed-undocumented`, and the skill body and `reference/surfaces.md` no longer
  call `.last-cleanup` the sweep's watermark as documented fact.
- **audit-install-state: SKILL.md gains Phase 0 (whose tree is this) and a `## Next` section, and
  drops under the skill-quality soft line cap** by pointing at the reference files for detail the
  hub duplicated.

## [0.48.2]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and
  defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's
  em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, every skill body, and the contexts and references under
  `plugins`, `observability`, `lanes`, `known-issues`, `changelog`, `inventory`,
  `audit-install-state`, and `audit-skill-visibility`) are rewritten as a comma, a period, a colon
  where a definition or list follows, or a restructured sentence. No command, flag, exit code,
  scope rule, or telemetry field changed.
- **The sync report template is rewritten at both of its homes, and they match again.** The
  canonical fenced block lives in `skills/plugins/SKILL.md` and a verbatim copy lives in
  `skills/plugins/context/sync.md`. The detector strips fenced blocks from prose scanning, so a
  report template can emit an em dash while its file reports zero findings; rewriting one copy
  alone would have left the pair mismatched. Both now use the colon form, along with the
  `observability` report templates in `context/output-format.md` and the four emitted warning
  strings in `context/data-sources.md`.
- **A released entry's quotation of an emitted string follows it.** `[0.38.1]` quotes the `In-repo:`
  row's `skipped` state verbatim, so it now reads `skipped: no project context resolved`, matching
  what the skill emits.
- **Reflexive `load-bearing` and `seam` become the concrete word each stood for**, and two table
  cells whose whole value was a bare em dash, meaning "no note", render `n/a`.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.42.13]`, `[0.42.9]`, `[0.42.7]`, `[0.42.5]`, `[0.42.2]`, `[0.41.0]`, `[0.38.21]`,
  `[0.38.10]`, `[0.38.1]`, `[0.38.0]`, `[0.37.1]`, `[0.37.0]`, `[0.36.0]`, `[0.35.4]`, `[0.35.2]`,
  `[0.35.1]`, `[0.35.0]`, `[0.34.0]`, `[0.33.2]`, `[0.33.1]`, `[0.33.0]`, `[0.32.8]`, `[0.32.7]`,
  `[0.32.6]`, `[0.32.5]`, `[0.32.3]`, `[0.32.1]`, `[0.32.0]`, `[0.31.11]`, `[0.31.8]`, `[0.31.7]`,
  `[0.31.1]`, `[0.31.0]`, `[0.30.0]`, `[0.29.2]`, `[0.29.1]`, `[0.29.0]`, `[0.28.5]`, `[0.28.4]`,
  `[0.28.3]`, `[0.28.2]`, `[0.28.1]`, `[0.28.0]`, `[0.27.6]`, `[0.27.5]`, `[0.27.3]`, `[0.27.2]`,
  `[0.27.1]`, `[0.27.0]`, `[0.26.0]`, `[0.25.1]`, `[0.25.0]`, `[0.24.4]`, `[0.24.3]`, `[0.24.2]`,
  `[0.24.1]`, `[0.24.0]`, `[0.23.2]`, `[0.23.0]`, `[0.22.1]`, `[0.22.0]`, `[0.21.6]`, `[0.21.4]`,
  `[0.21.2]`, `[0.21.1]`, `[0.21.0]`, `[0.20.0]`, `[0.19.3]`, `[0.19.1]`, `[0.19.0]`, `[0.18.3]`,
  `[0.18.2]`, `[0.18.1]`, `[0.17.3]`, `[0.17.2]`, `[0.17.0]`, `[0.16.0]`, `[0.15.4]`, `[0.15.3]`,
  `[0.15.1]`, `[0.15.0]`, `[0.14.0]`, `[0.13.1]`, `[0.11.0]`, and `[0.9.0]`. Wording only; every
  entry's facts are unchanged.
- **`audit-native-overlap` renders `docs/NATIVE-SURFACES.md` without em dashes.** The generated
  view is gated by a sync check, so its em dashes could only be fixed at the source. In
  `scripts/overlap.py` the header prose, the verdict and observation lines, and the budget-caveat
  sentence take a colon or a period, and the empty-tally placeholder renders `none` rather than a
  bare dash. The reason, detail, and recheck-trigger strings in `docs/native-surfaces/records.json`
  are reworded the same way. Every verdict, hedge, date, version string, integrity hash, and
  surface name is unchanged; only punctuation and the wording a clean rewrite needed moved.
- **Changelog, in-place correction to the released `## [0.42.5]` entry:** its `--from` bullet
  drops the filler phrase `in order to` (`to recompute a block the caller was already holding`).
  Wording only; the entry's facts are unchanged. Found by the repo-wide `/ai-slop:audit` run
  (#3987).

## [0.48.1]

### Changed

- **Seven thin audit hooks collapsed into one event-dispatching emitter.**
  Each hook was a near-copy of its siblings differing only in the event it
  answered and the fields it reported, so a fix to the envelope had to be
  applied seven times. One emitter now dispatches all seven rows. Every
  envelope is byte-identical to the one its hook produced, verified per row.
- **Every JSONL record is built by one formatter.** The record shape was
  spelled at each write site, so a field could be added in one place and
  missed in another. Writers now hand fields to one formatter that builds and
  escapes the line from shell builtins, which also removes a `jq` process per
  event from the telemetry sink.
- **The skill-usage store path is resolved by one policy for the writer and
  the reader.** The two had resolved it separately, so a configuration that
  moved the store could be honored by one and not the other. The reader's
  `--print-store` arm, which is how the Python auditor gets that one path,
  needs no `jq`: it resolves and prints, and only the report reads the store.
  The skill body's own call now passes `--data-root`, which the `data-dir`
  scope requires and the other two ignore, so one documented command serves
  every scope.
- **Vendored `hook-utils.sh` refresh**, carrying the shared library's single
  exit arm, its ceiling-bounded parent walk, and the retirement of seven
  value-printing helpers that only wrapped their caller-writes-to-a-variable
  twin.

## [0.48.0]

### Added

- **`observability`**: a read-routing boundary row pointing API-application cache health at
  the platform's cache diagnostics API (beta, per-request miss reasons), keeping the skill
  scoped to local Claude Code telemetry while routing the other case.
- **`audit-native-overlap` self-check**: a new blocking problem naming every non-`defer`
  extraction-evidence store row whose component carries no `## Boundary` section. The
  convention requires the Boundary section to land in the same change as its row, so a row
  without one is a recorded verdict the model never reads. It breaks the store (exit 1)
  rather than degrading it: a consumer gate passes a degraded run because degraded reports a
  condition this repository cannot fix by editing its own files, and a missing section is
  fixable in the change that adds the row. `defer` rows and agent components owe nothing.
- **`audit-native-overlap` parity ties a Boundary section to its row's surface**: a row with
  `baked.boundary_section` true now needs a `## Boundary` section that names that row's native
  surface as a code span, not merely the heading. A component can carry a Boundary section for
  a surface the registry has no row for, and a component overlapping several surfaces carries
  one section owing each of them a mention, so a presence-only check let a row claim a section
  written for something else. A leading slash is accepted, so a surface written as a command
  satisfies a row whose name carries none.

### Changed

- **`audit-native-overlap` apply step**: the skill body now describes the two baked surfaces
  separately. The `## Boundary` section is budget-free and lands with the store row on
  invocation; only the description phrase is the gated `apply` step, because it spends
  description budget on every session. The parity rule is unchanged: every baked description
  phrase traces to a row, and a row without a phrase is legal pending-sweep state.
- **`audit-native-overlap` tests**: the fixture repository seeds its default component with a
  Boundary section naming its surface so the base row is parity-clean, and the suite gains
  cases for the missing-section problem, for a section written for another surface, for a
  generic heading whose text names the surface, for one section carrying two rows, for a
  surface named only in prose, for `defer` rows owing no Boundary, and for a row whose only
  missing surface is the description phrase.
- **`audit-performance`**: a `## Boundary, the bundled doctor skill` section: `doctor` inspects
  slow hooks and the release channel and offers to fix, `claude doctor` prints read-only
  diagnostics, this skill measures while it is slow and refuses deletion. Routing, a mutation
  gate (never chain into a `doctor` fix), and an availability rule. Four-part records in
  `reference/bundled-doctor.md`.
- **`audit-skill-visibility`**: a `## Boundary, the bundled doctor skill and /skill-doctor`
  section beside the existing description phrase: both native surfaces answer "which skills are
  unused versus their cost, right now", this skill separates starved from unwanted from
  unobservable and never disables. Four-part records in `reference/bundled-doctor.md`.

## [0.47.1]

### Fixed

- **`session-event-log.sh` no longer accepts a `stdin_read_timeout` that disables the log.** A
  `0` (also `0.0`, `00`), a positive value under 10 µs, or a fractional value on a Bash before 4.0
  reached `read -t` unchanged; `read` returned at once with nothing read, the loop broke on the
  empty chunk, and the hook exited 0 having written no event line and printed nothing. The
  producer now applies the same rejection rules `hook::resolve_read_timeout_to` applies to the
  variable and falls back to the default of 2, so an env-block value outside the manifest's
  `min: 1` cannot silently empty the observability store. Regression cases cover the four values.

### Changed

- **`lib/state-key.sh`:** replica synced with the canonical copy. The non-repository rung now
  hashes the physical working directory, so one directory reached through two spellings keys once,
  and an exported `CDPATH` can no longer redirect `cd` or add a line to stdout.

## [0.47.0]

### Added

- **`morning-brief` reads sections 1-4 from REST when the host serves only a pinned
  set of GraphQL operations.** The `gh` subcommands ride GraphQL; on the HTTP 403 "not
  enabled for this session" shape the script switches transport for the rest of the
  run, names it in the header, and re-reads queue counts, the merge-ready list, parked
  decisions, and lane telemetry from repository-scoped `gh api repos/...` endpoints.
  The merge-ready REST path reads `mergeable_state` per open PR under a `--pr-limit`
  cap (default 50) and reports a capped read as PARTIAL; review decisions have no REST
  field and render `n/a`. The stranded-findings section needs review threads, which
  have no REST read, so it renders UNREADABLE there instead of an all-clear.
- **`morning-brief` resolves owner/repo from the checkout's `origin` remote when
  `gh repo view` is unavailable**, and names the source in the header.

### Fixed

- **`morning-brief` rendered an all-clear or an absence over an unreadable source.**
  The stranded-findings section only checked the body for an `errors` key and ignored
  gh's exit status, so a `{"message":...}` error body (the REST and 403 shape) rendered
  as "every merged PR in the window is clear"; the telemetry section could not tell a
  failed search from an absent issue and printed "no telemetry issue found"; the queues
  section printed `?`. Every section is now one of data, empty, or UNREADABLE, the
  header counts the unreadable sections, every `gh` call checks its exit status, and
  error detection covers both the `errors[]` and the `message` body shapes. Exit code
  5 means every section was unreadable; a partial brief still exits 0.

## [0.46.0]

### Changed

- **`changelog` `status` reads a read marker, never commit bodies.** The applied version comes
  from the marker line of the repository's Claude Code ledger (`docs/upstream/claude-code.md`,
  override `CLAUDE_OPS_CHANGELOG_LEDGER`), falling back to the highest version a Conventional
  Commits SUBJECT of the form `address Claude Code v<A>..<B> changelog` names. The previous
  `git log --grep` over message bodies matched every doc whose recency stamp cited a Claude Code
  version: on this marketplace it reported 13 applies where the true count was zero.
- **`diff` and `apply` take a range.** `vA..vB` is inclusive at both ends, `vX` is one release,
  and no argument means every release newer than the read marker up to the newest published.
- **`fetch` cites the upstream-drift fetch route** (`curl` the raw `.md`, slice the release
  blocks locally, check the first heading) instead of carrying its own dated WebFetch caveats.
  The spoke keeps only the page-specific shape: the `<Update label>` block, `[VSCode]`-tagged
  items, and the no-change placeholder line.

### Added

- **`scripts/changelog-status.sh`**, the first step of every `changelog` action: marker
  resolution, installed vs newest release, the range with its release list and core-item count,
  and the replay cap. It fetches the changelog itself by the raw-markdown route, takes
  `--changelog <file>` to reuse a copy, and `--no-fetch` to read the marker alone. The skill's
  pre-computed context line runs it with `--no-fetch`, so the marker is in context on every
  invocation. `changelog-status.test.sh` covers it.
- **A replay cap** of ten releases or 300 core items (`--cap-releases`, `--cap-items`, or the
  `CLAUDE_OPS_CHANGELOG_CAP_*` variables). Past it, `diff` and `apply` stop and recommend a
  docs-conformance recheck of the components followed by a marker reset, because the current docs
  already carry the cumulative state and replaying items past the cap costs more than it returns.
- **Three evals with fixtures**: the marker line is read, commit-body mentions are ignored, and a
  range past the cap stops with the recommendation. They replace the eval that asserted
  git-history-derived status.

## [0.45.4]

### Fixed

- **`observability`'s pre-compute pipeline line prints no option tier.** The line could carry no
  option value (a `${user_config.*}` never rides inside shell-executing content), so its sixth
  line printed manifest defaults a reader could take for the effective state. The pre-compute
  line now runs the probe with `--observed`: the sixth line carries the envelope count and names
  the section 2.6 re-run, which is fed the options the skill body renders as plain content and
  is the one place the options render.

## [0.45.3]

### Fixed

- **`observability` loads when no `session_event_log_*` option is configured.** The two
  pre-compute lines passed `${user_config.*}` placeholders inside a shell command; a placeholder
  the harness leaves unrendered is a bash `bad substitution`, one failed pre-compute line aborts
  the whole invocation, and a rendered value would be re-parsed by the shell, which is why the
  plugins reference has shell-executing fields reject `${user_config.*}`. The pre-compute lines
  now pass no option: the options render as plain content, the probe lines report the manifest
  defaults, and the skill body re-runs the probe with the rendered values from its own Bash call.
  A regression test asserts that no pre-compute line references `user_config` and runs each
  probe-invoking line through bash.
- **The pipeline line names its two tiers.** `envelope:` counts the rows the telemetry sink wrote
  for the audit hooks, the `source: "envelope"` rows in `sessions/*.jsonl` plus every line of the
  shared `hook-events.jsonl` (the legacy shape for a payload with no session id), which the
  event-log switch never governed, beside `event log: on|off`, so `off` next to a populated root
  no longer reads as a contradiction.

## [0.45.2]

### Fixed

- **`claude-ops-paths.sh` nearest-existing-ancestor walk stops when `dirname` returns its
  own input.** The loop ended only at `/` or `.`; on Git Bash `dirname C:` answers `C:`, so a
  project directory whose ancestors do not exist spun forever, forking a `dirname` per pass.
  Reached only when no ancestor of the configured destination exists, but the callers are the
  skill-usage hooks, which fire on every `Skill` tool call and every prompt expansion, so the
  cost is their 5s hook timeout paid on each one and the telemetry write lost.

## [0.45.1]

### Changed

- **`plugins` `fleet-state.sh` comments** state the current `pwd -W` fallback and
  the catalog-version lookup without past-tense narration of earlier implementations.

## [0.45.0]

### Changed

- **The `plugins` skill's `sync` and `audit` run Steps 1-5b through one `sync-run.sh`
  invocation with a JSON digest, instead of the model driving each step by hand.**
  A current-fleet run now costs 2 model turns where it cost 14.
- **`cache-content-check.sh` batches fleet-wide** instead of spawning per plugin: 400
  spawns fall to 17, and the authoring host's wall clock drops from roughly 100 s to
  roughly 15 s.
- **Step 5b calls the checker once, not twice.**
- **A journal-creation failure now exits 2 before any mutation, instead of degrading.**

### Fixed

- **`--only-install` keeps first-pass update and projection failures in the
  replacement digest.** Successful moves already survived through the move
  ledger; a failed `claude plugin update` or a failed projection did not, so the
  digest that supersedes an `ask`-policy stop could report a successful sync
  while a plugin remained stale.
- **The batched cache-content join attaches a blob to every matching source
  directory, not only the longest.** Nested marketplace sources such as
  `plugins/alpha` and `plugins/alpha/nested` previously each received the blob
  from their own `ls-tree`; longest-match-only dropped the nested subtree from
  the ancestor's expected tree, so a healthy ancestor cache was reported
  `stale-content` and a hole in that subtree was reported as a match.

## [0.44.6]

### Changed

- **audit-install-state, audit-skill-visibility:** the CSV formula-injection fixture uses a directory name legal on every host, and the skill-visibility wrapper embeds its throwaway marketplace paths in the host's native spelling, so both suites run on Windows as well as Linux; neither shipped script changed (prompt-audit follow-up F10).

### Fixed

- Restored the capability clauses main added after the fork to the plugin description: the Windows
  kernel-object census in `audit-performance`, the per-session hook event log and its per-session
  report in `observability`, the setup action's skill-usage and hook-log roots, and the sink's
  per-session envelope routing. The catalog names every capability this plugin still ships.

## [0.44.5]

### Changed

- **audit-install-state, audit-native-overlap, inventory, changelog, lanes, observability, plugins:** nine undated harness and upstream-issue claims carry a four-part record naming the claim, its basis, the date and CLI version it was verified against, and a recheck trigger; the `CLAUDE_PLUGIN_DATA` export claim, the three no-hot-reload facts, and the WebFetch truncation window each become one owner record with the restatements pointing at it; four measured figures with no producing script are dropped and the rules around them kept; the `lanes` and `observability` pre-compute notes cite the cross-plugin gather-block record (prompt-audit follow-up F6).

## [0.44.4]

### Changed

- **audit-install-state, audit-native-overlap, audit-performance, audit-skill-visibility, inventory:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.44.3]

### Fixed

- **The `plugins` skill's `audit` action now takes Step 1's pre-refresh snapshot, so
  its catalog-regression check keeps its first interval
  ([#3937](https://github.com/melodic-software/claude-code-plugins/issues/3937)).**
  The regression check added in 0.44.0 diffs consecutive run-journal snapshots and
  names the first interval in which a catalog moved backward; the earliest snapshot
  in that chain is `pre-refresh.<mp>.json`, which Step 1 wrote in the same code fence
  as its `claude plugin marketplace update` call. Because `audit` replaces every
  mutating call with a prediction, the skill read Step 1 as wholly mutating and said
  so outright ("Step 1 never runs"), so an `audit` run's check started at `pre` and
  lost the interval that isolates the refresh point. Step 1 now separates the two:
  the snapshot is a read taken by both actions, and only the refresh is `sync`-only.
  The interval's meaning is stated per action: under `sync` a regression across
  `pre-refresh` to `pre` is that run's own refresh pulling a source that moved
  backward, under `audit` it is the checkout changing under the run. `audit`'s
  scratch directory is now created before Step 1 rather than before Step 2. The
  run journal's `pre-refresh.<mp>.json` row, `SKILL.md`'s action table and "Action:
  audit" section, and the `audit-issues-zero-mutating-calls` eval read correctly for
  both actions.

## [0.44.2]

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

## [0.44.1]

### Changed

- **`hook-failure-audit` costs half the processes it did on a turn with no hook failure.** The
  Stop-event detector timed out 113 times in the #3508 window at a 21.9 s average, and the cause was
  redirection placement, not the per-field `jq` forks the parent issue blamed (shard #3520 and PR
  #3788 established that twice). Bash runs the command of a command substitution in the
  substitution's own subshell and skips the extra fork only when that command carries no redirection
  of its own, so `$(wc -c <file 2>/dev/null)` and `$(cat -- file 2>/dev/null)` each paid a whole
  process for a redirect. Six sites in `hook-failure-audit.sh` changed and no shared library did:
  `wc` now names the file and `read` drops the filename column; the `read_window` helper is gone and
  `grep` opens the transcript directly under the tail cap instead of being fed by `cat` through a
  function call that was a second subshell; the marker read is `$(<file)`, which forks nothing at
  all; the marker write strips carriage returns in the shell rather than through a `tr` pipeline;
  the marker directory is probed with `-d` before `mkdir -p` spawns; and the two payload fields come
  from one `hook::jq_fields` pass instead of two `hook::jq_field` calls. Over the tail cap the
  `tail | sed | grep` pipeline and its redirect placement are untouched, because a pipeline element
  forks either way and hoisting the redirect would newly silence `sed` and `grep`. The common path
  went from **18 process creations and 6 execs to 9 and 4**, measured with `strace -ff -e
  trace=clone,clone3,fork,vfork,execve`; the equal-work `execve` drop is one batched `jq` and two
  removed helper processes, not removed detection. Wall clock is not reported: a Linux runner says
  nothing about the Windows spawn tax the budget binds to, and on the #3508 host one creation costs
  180-2,841 ms. `hook-failure-audit.test.sh` gains an strace budget assertion on both counts, since
  xtrace cannot see these forks (it reads command positions), and the plugin README states the
  measured share per hook-budget Rule 1.

## [0.44.0]

### Fixed

- **The `plugins` skill's `sync` no longer rolls the fleet back when a marketplace
  catalog reads lower than what is installed ([#3930](https://github.com/melodic-software/claude-code-plugins/issues/3930)).**
  Steps 2 and 3 selected update candidates on string INEQUALITY and then called
  `claude plugin update` for each unconditionally, so a `directory`-source
  marketplace whose checkout was parked on an old branch turned the whole sweep
  into a downgrade, which the CLI printed as `updated from X to Y` and the report
  template, having only an `Updated:` row, presented as a successful update.
  `fleet-state.sh` now compares direction: both versions are parsed to a numeric
  `major.minor.patch` triple, and a catalog triple lower than the installed one is
  a proven downgrade, withheld from `update-candidates-user` and the new
  `update-candidates-project`. The compare ignores prerelease suffixes, so a
  numeric tie is not a downgrade, and anything unparsable or unknown stays a
  candidate, the same fail-open posture the existing null handling keeps.
- **A failed marketplace refresh no longer widens the sweep.** Step 1's fallback
  swept `--ids installed-user` unconditionally when the refresh failed. A failed
  refresh means the checkout is untrusted, and acting unconditionally on an
  untrusted catalog is the rollback path, so Step 3 keeps the guarded selector and
  reports the ids it withheld as already-current as a lower bound that may still be
  behind upstream. `installed-user` stays available in the script for a caller that
  wants the whole set; it is no longer part of the sync algorithm.
- **A backward move is unprintable as `Updated:`.** Step 6 classifies every
  `<old> -> <new>` pair by the same triple compare: forward or unreadable renders
  under `Updated:` (unreadable flagged `(direction unknown)`), backward under
  `Downgraded:`. That covers the fail-open ids whose catalog version could not be
  read and which therefore reached the CLI unguarded.
- **`converge` blocks the update-to-highest strategy when the catalog is below the
  highest installed scope.** `claude plugin update` installs the catalog version,
  not the sibling scope's, so with a backward-moved catalog that strategy rolled
  the lagging scopes back instead of up. Step 2 now compares
  `catalog_versions[<id>]` to the highest `scopes[].version` and emits the row as
  BLOCKED, naming both versions and the likely cause; null or unparsable stays
  fail-open. `converge` has no downgrade opt-in: `--allow-downgrade` is a `sync`
  argument only.
- **The `plugins` skill no longer presents its `sync` run journal as a recovery
  source that survives `claude plugin marketplace remove`
  ([#3931](https://github.com/melodic-software/claude-code-plugins/issues/3931)).**
  The journal is written under `${CLAUDE_PLUGIN_DATA}`, and removing a marketplace
  from its last remaining scope while plugins from it are still installed deletes
  every install record keyed to that marketplace at every scope, deletes each
  plugin's persistent data directory and the journal with it, and clears the
  marketplace's `enabledPlugins` and `pluginConfigs` entries. Nothing in the skill
  said so, and unlike `plugin uninstall` this subcommand has no `--keep-data`
  option to preserve the data directory. `gotchas.md` now carries the effect list,
  the rule that `marketplace remove` is never a remediation for a bad `sync`, the
  copy-the-journal-out and per-plugin `uninstall --keep-data` alternatives, and a
  four-part verification record; `sync.md`'s "Run journal" states the durability
  boundary; `scope-semantics.md` separates its post-`uninstall` observation from
  the still-installed case. The CR-safe loop illustration in `gotchas.md` now
  feeds `update-candidates-user`, matching the guarded selector Step 3 sweeps.

### Added

- **`fleet-state.sh` gains two selectors.** `update-candidates-project` is the
  guarded form of `current-project` that Step 2 now sweeps, emitting `id\tscope`;
  `downgrade-candidates` names the withheld set across user scope and the current
  project, emitting `id\tscope\t<installed>\t<catalog>`. `current-project` is
  unchanged: it names a set, and keeping it unguarded keeps that meaning.
- **`sync` gains `--allow-downgrade`, a position-independent flag.** Without it, a
  proven downgrade is reported under `Action needed` with both versions and the
  likely cause (a marketplace source that moved backward), and the remediation
  named is to fix the source and rerun, not to accept the rollback. With it, those
  ids are swept with `-s <scope>` from the selector's own line and reported under
  `Downgraded:`. `audit` ignores the flag and predicts
  `Would withhold: <N> downgrade(s)` beside `Would update`.
- **A `pre-refresh.<mp>.json` run-journal snapshot and a catalog regression check.**
  Step 1 saves it for each marketplace before that marketplace's refresh, so Step 6 can diff `catalog_versions` across
  every consecutive saved snapshot (`pre-refresh`, `pre`, `mid`, `post`) and report
  the FIRST interval in which any id's catalog version moved backward, which is the
  signal that names the cause. The diff is report-only and never feeds an id to the
  CLI.

## [0.43.1]

### Added

- **`/skill-doctor` has its own native-surfaces row, pinned to the upstream commit
  that added it.** The store recorded the surface inside the `doctor` row with a note
  saying a dedicated row was owed and blocked on an upstream commit pin. The pin is
  `d7dbd9a09f59775726ed14bbea8fc9dfdff62f7b` in `anthropics/claude-code`, the commit
  that added the `## 2.1.261` CHANGELOG heading and the `/skill-doctor` bullet under
  it, read from that commit's own diff rather than from the rendered changelog page.
  The row lands in the built-in-command lane, not the bundled-skill lane: upstream's
  all-commands table lists `/skill-doctor` without the `[Skill]` marker it puts on
  `/doctor`, `/run`, `/run-skill-generator` and `/simplify`. Recording it as an
  `upstream-source` observation is what puts the commit under the self-check's
  existing pin rules, which refuse such a row with no commit in its detail and
  compare every recorded commit against `self-check --upstream-sha`.

### Changed

- **`audit-skill-visibility` gates `/skill-doctor` and `/doctor` separately.** One
  row standing in for two surfaces meant one presence gate for two surfaces, and the
  two are not gated by the same thing: `/doctor` answers to `DISABLE_DOCTOR_COMMAND`,
  `/skill-doctor` to a minimum version and to feature-flag fetching, and upstream
  documents it as unavailable over Remote Control besides. A session can resolve
  either, both, or neither, so the description's Not-for clause, the Purpose section
  and the Scope boundary table now name each surface behind its own gate. The
  shipped text no longer states a version for `/skill-doctor`: upstream's CHANGELOG
  announces it at 2.1.261 while `commands.md` and `skills.md` say v2.1.252 or later,
  and a routing line does not need to settle that. The `doctor` row keeps its own
  verdict and routing, re-verified against the current `/doctor` docs row, and its
  debt note is gone.

## [0.43.0]

### Fixed

- **The two unkeyed plugin-data artifacts are keyed by project, so one project
  stops being served another's.** `${CLAUDE_PLUGIN_DATA}` resolves to
  `~/.claude/plugins/data/{id}/` and carries no project, checkout or worktree
  segment ([plugins reference](https://code.claude.com/docs/en/plugins-reference),
  § Persistent data directory), so `reports/claude-observability-<date>.md` and
  `check-all-output/` were one artifact per MACHINE. Both now sit under
  `lib/state-key.sh`'s `<repo-identity>/<worktree-discriminator>`, the scheme
  [`docs/conventions/plugin-data-report-keying/`](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/plugin-data-report-keying/README.md)
  rule 1 defines:
  - `observability --write` resolves its path by running the new
    `skills/observability/scripts/report-path.sh`, which prints
    `reports/<state-key>/claude-observability-<date>.md` and creates the parent.
    The report's source is the hook event log inside the checkout
    (`session_event_log_dir`, project-relative), so the key's worktree split is
    the behavior this artifact needs.
  - `known-issues check-all` asks `scripts/check-all.sh --print-output-dir` for
    its scratch directory, now `check-all-output/<state-key>`. The collision
    here was not merely a lost file: the registry is project-relative whenever
    the `registry_dir` option is set, and a reproduction on the pre-fix script
    had project A read project B's registry rows back out of the shared
    directory and report them as its own.
  - Both fail closed when the state key cannot be derived. Falling back to the
    unkeyed path would silently restore the collision.
- **Migration follows rule 3: nothing reads the old locations.** An artifact
  written under the unkeyed layout has no project segment, so nothing records
  which repository produced it and it cannot be adopted into any key without
  inventing that attribution. Both scripts NAME such leftovers on stderr as
  files the operator may delete, and neither reads, moves, nor derives from
  one. Existing reports and scratch files stay where they are.
- **`check-all.test.sh`'s row-count assertion stopped being vacuous.** It called
  an `assert_eq` the file never defined, so the case printed
  `assert_eq: command not found` and passed regardless of the count.

## [0.42.23]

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

## [0.42.22]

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

## [0.42.21]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.42.20]

### Changed

- **`marketplace remove` cache residue is recorded with a version stamp.** Verified 2026-09-06 on
  Claude Code 2.1.263: after install, uninstall, and `marketplace remove` of a throwaway local
  marketplace, the three registry files were byte-identical to their pre-add copies while
  `~/.claude/plugins/cache/<marketplace>/` stayed on disk, as on 2.1.261. New this pass: the
  uninstall wrote a `.orphaned_at` marker into the version directory and the marker survived the
  marketplace removal, so the tree is on the documented 14-day sweep clock rather than a permanent
  orphan, provided some plugin remains installed. `scope-semantics.md` gains the section with the
  recipe and a durable recheck trigger; `audit-install-state`'s plugins-tree description carries the same
  rule, naming an unmarked version directory as the case nothing sweeps.

## [0.42.19]

### Fixed

- **The `plugins` skill's `userConfig` unset-key claim is re-verified, and the failed 2.1.261
  control is explained.** Re-run 2026-09-06 on Claude Code 2.1.263 with a throwaway local
  marketplace: a key set in real user settings substitutes into skill content, an unset sibling
  renders the literal `${user_config.<key>}` placeholder rather than the manifest default (the
  current plugins-reference page says the default is used; the render says otherwise, and the
  skill trusts the render). The earlier probe's control failed because its `--settings`
  `pluginConfigs` payload put the key directly under the plugin id; the effective shape nests it
  under `options`, and with that shape `--settings` substitutes exactly like user settings. No
  regression, and `install_new` needs no fallback beyond the existing "placeholder means `ask`"
  rule. `SKILL.md` carries the corrected recipe (`claude plugin install <id> --config k=v` writes
  the shape); `scope-semantics.md` records the `options` nesting and the version stamp.

## [0.42.18]

### Changed

- **The `plugins` skill's two open probes on project-scope records are now verified facts.**
  Re-run 2026-09-06 on Claude Code 2.1.263 in a scratch repository: a committed `enabledPlugins`
  block whose `true` entries duplicate user-scope installs writes one project-scope record per
  entry at the first session start in that checkout, pinned to the user scope's version and pointing
  at its existing cache directory; a `false` entry writes no record and disables the plugin for
  that session. `scope-semantics.md` records both with the recipe and drops the "open probe" and
  "hypothesis" wording; `SKILL.md`'s stale-records section names the block as the source instead of
  a candidate. Also recorded: `uninstall -s project` rewrites the checkout's committed settings
  file. Evidence for the remediation decision on #3688, which stays open.

## [0.42.17]

### Changed

- **The reference sink's header states the route it actually takes.** 0.42.11 moved
  routing to the envelope spine (`.session_id // .data.session_id`) but left the
  header saying the route is "decided by the envelope's `data.session_id`". That
  header is the file's only description of the rule, so a reader of the sink got
  the pre-1.1 answer while `docs/conventions/hook-telemetry/README.md` gave the
  right one. The header also states the spine key as OPTIONAL, matching contract
  1.1: a producer carries `session_id` when its payload held a well-formed one
  and omits it otherwise, in which case this sink takes the legacy route.
  Comment only, in both the plugin copy and the repo-local `.claude/hooks/`
  copy; no behavior change.

## [0.42.16]

### Changed

- **Production hooks locate the hook directory with parameter expansion, not `dirname`.**
  GNU Bash forks a subshell for every command substitution even when the body is a
  builtin (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash that fork
  is a process. `${BASH_SOURCE[0]%/*}` equals `dirname` for every shape BASH_SOURCE
  takes; the fallback covers a bare filename, where the strip is a no-op and
  dirname answers `.`. What the hook checks is unchanged.

## [0.42.15]

### Changed

- The `plugins` skill writes its native-Windows path examples with placeholders: `cache-content-check.sh`
  and `fleet-state.sh` say `C:\Users\<user>\...`, and the `projectPath` gotcha says
  `D:\repos\{repo}` against `/d/repos/{repo}`. The org machine-specific-path detector reads a
  literal user-home or checkout path as a leaked machine path whatever the surrounding prose says,
  and the placeholder form states the same contrast without tripping it. The gotcha uses braces
  rather than angle brackets because a `<` directly after a backslash is the GNU word-boundary
  escape `\<`, which the shell-portability gate reads as a GNU-only construct.

## [0.42.14]

### Changed

- **The `plugins` skill now records where project-scope install records come from, not only that it
  cannot reap them (#3688).** The skill already reported stale project-scope records and already
  said no CLI verb removes one by path, but it never said what produces them, so a user reading a
  count in the hundreds had no way to tell a careless install habit from a repo doing it on its own.
  A new `scope-semantics.md` subsection, "Where project-scope records come from, and why the skill
  cannot reap them", sources the mechanism: a repo's committed `.claude/settings.json`
  `enabledPlugins` block is the documented cloud install mechanism, and project scope outranks user
  scope. That every project-scope `true` merely duplicating a user-scope install still gets its own
  version-pinned record keyed by that checkout's absolute path is recorded as the leading hypothesis
  for local sessions, not as an established fact, because precedence alone does not establish the
  write and the probe that would has not been run. Nothing on either side of the boundary reaps the result: `git worktree remove` does not touch
  `~/.claude`, no CLI verb removes a record by path, and the "Cleaned up automatically" list in the
  claude-directory docs names nothing under `~/.claude/plugins/`. Changelog 2.1.224 shows the
  per-project records are a live mechanism rather than vestigial state. Synced plugins are recorded
  as the contrast case, enablement with no install record at all, so they are not mistaken for a
  source of these rows.
- **Two questions the docs do not answer are recorded as open probes rather than asserted.** Which
  code path writes the records locally is unverified, and one machine's 64 records sharing a single
  `installedAt` second is written down as one observation on Claude Code 2.1.261, not as the
  mechanism; the probe that would settle it is named. Whether a project-scope `false` writes any
  record is undocumented and untested. The file's opening promise that every claim below it was
  verified now names this subsection as the exception.
- **Pointers, not restatements.** The mechanism is stated once, in the new subsection.
  `SKILL.md`'s stale-records section gains a short paragraph naming the committed block as the
  leading candidate source, flagging the local write path as unverified, and pointing at the
  subsection, keeping its existing guidance that the tool owning those directories' lifecycle is
  where records should be dropped. A new gotcha covers the failure mode alone, reading a large
  absent-path count as careless installs, and cites the subsection rather than restating it. No
  remediation is proposed; that decision is open on the issue.

## [0.42.13]

### Added

- **A standing cache-content check in the `plugins` skill, so a version-and-sha match is no
  longer taken as proof that the files on disk are the build the record names (#3681).**
  `claude plugin update` re-points an install record's `gitCommitSha` without rewriting the
  plugin's cache directory when the manifest version number is unchanged across the two commits,
  because the cache is keyed by version. The record then claims the new commit while the directory
  still holds the older build, and every check the skill had passed in that state. On the reporting
  machine six plugins were in it at once, twelve stale files in the worst case, including a reviewed
  dispatcher and two `hooks.json` files. Any measurement or behavior test against those caches was
  a test of a different build. The new `cache-content-check.sh` byte-compares every file in a cache
  directory against the recorded commit in the marketplace clone, in both directions: a changed
  file, a file the commit has and the cache lacks, and a file deleted at the commit but still
  sitting in the cache. It runs as Step 5b of `sync` and of `audit`, ungated, because an unchanged
  version number is exactly the case in which every other step reports success. Cache-only files the
  marketplace repo's own `.gitignore` covers are excluded: a cache directory is a live plugin root,
  so it accumulates `__pycache__` and vendored dependencies that were never in any commit, and
  without that filter three installs on the authoring machine reported stale on generated state
  alone. The report gains a `Cache content:` row naming the affected ids and the remediation that
  was proved to work, which is removing that version's directory and re-running the update.
- **The check reports and never repairs, and never reaches the network.** It writes no state file,
  removes no cache directory, and does not `git fetch` a commit the marketplace clone lacks. A
  missing commit is reported as `sha-not-local` and counted as unverifiable rather than as a pass,
  because fetching it would be a mutation the audit does not perform and would erase the very
  condition the verdict exists to report. A project-scope record whose `projectPath` is not on this
  machine is counted as skipped rather than verdicted, on the same reasoning the skill already
  applies to stale project records: absent is not dead.
- **The compare reads the plugin's source path from the RECORDED commit, not from the marketplace
  clone's current checkout.** A plugin directory renamed or moved after the recorded commit was
  otherwise looked up under its present-day path against an older tree, and `git ls-tree` treats a
  pathspec that matches nothing as success with empty output rather than an error, so every file in
  a perfectly healthy cache became an extra and the install reported `stale-content`. The manifest is
  now read with `git show <sha>:.claude-plugin/marketplace.json`, with no fallback to the checkout,
  so the source path and the expected tree describe the same revision. A pathspec that still matches
  nothing at that sha gets its own `no-source-at-sha` verdict, counted unverifiable, so an empty
  expected tree can never be reported as a content difference. The manifest read is cached per
  distinct sha rather than paid per install record.
- **Pathnames travel NUL-separated end to end.** `ls-tree -z`, `find -print0` and `check-ignore -z`
  replace their line-oriented forms. Without `-z`, git quotes and escapes any pathname carrying
  non-ASCII, a tab, a newline or a backslash, and the compare then read that quoted spelling and the
  raw path as two different files. An unchanged accented filename was reported as both
  missing-from-cache and extra-in-cache. `git hash-object --stdin-paths` has no `-z` switch, so a
  cache path containing a newline, and only that character, is hashed by its own process instead.
- **Tracked symlinks are compared mode-aware instead of reported missing.** A symlink is an ordinary
  blob whose content is the link target text, but `find -type f` excluded it, so every tracked link
  read as permanently missing from the cache. The cache walk now enumerates links as well as regular
  files and hashes a link's `readlink` output, which is what git itself stores.
- **Install records are decoded with a US (0x1f) separator rather than a tab.** Bash treats tab as
  IFS whitespace, so an empty middle column collapsed: a record carrying no `gitCommitSha` shifted
  its `installPath` into the sha field and reported `install-path-missing` with a fabricated sha
  instead of the honest `no-git-commit-sha`. This is the separator `fleet-state.sh` already uses for
  its own internal records.
- **Route (b) of the three the issue offered, taken deliberately.** Route (a), a repo rule that
  every plugin change bumps the version, prevents nothing already delivered and depends on every
  future author remembering it; route (c), an upstream report, has no delivery date this repo
  controls and leaves the machine undetected in the meantime. Route (b) is a check that runs on
  every sync and audit, needs no author discipline, and holds whatever upstream does. It does not
  preclude the other two.

## [0.42.12]

### Changed

- **`audit-skill-visibility` routes the one-shot unused-versus-context-cost question to
  `/skill-doctor` as well as `/doctor`.** Claude Code 2.1.261 added `/skill-doctor` ("show which
  loaded skills go unused and what they cost in context, so you can prune them"), which is the
  unused-components check this skill's native-surfaces row already deferred to `/doctor` for.
  That row's recheck trigger fired; the description's Not-for clause, the body, and the Scope
  boundary table now name both surfaces behind a presence gate, per the native-references
  convention, and the existing store row records the fired trigger with the 2.1.261 CHANGELOG
  evidence and re-verifies its date. This container runs 2.1.258 and cannot extract the new
  surface, and a dedicated `skill-doctor` row needs an upstream commit pin the session could not
  obtain in scope, so that row is deferred and named in the evidence. Verdict unchanged:
  `complementary`.

## [0.42.11]

### Changed

- **Telemetry envelope at contract 1.1, and the reference sink reads the spine
  first.** The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope a fleet producer emits, each only when present as a plain id.
  `hook-telemetry-sink.sh` (and the repo-local copy under `.claude/hooks/`)
  now routes on the spine `session_id` and falls back to `data.session_id`,
  which the nine audit hooks still send, so envelopes from producers on 1.0
  keep their route and every producer on 1.1 lands in
  `sessions/<session_id>.jsonl`. The per-session report's "hooks fired" table
  therefore covers the formatters and guards, not only the nine audit hooks
  (#3758). `schema_version` reads `1.1`; the sink suite pins the spine route
  and its precedence over the data key. Numbered above 0.42.9 (#3765) and
  0.42.8, which a sibling change holds.
  The four keys are read from the payload ROOT only, so a same-named key inside
  `tool_input` or `tool_response` can never reach the spine and file a row
  under another session; above a 65536-byte payload only the region ahead of
  the first nested container is read, which omits `tool_use_id` rather than
  guessing it (#3784). A row in the per-session report is therefore the
  harness's own id, never a tool argument.

## [0.42.10]

### Changed

- **Restored the plugin description content #3770 dropped.** That change
  reverted this manifest's `description` to a pre-#3750 state, losing the
  per-session hook event log, the setup action's log-root and guard wording,
  the sink's per-session routing, and `audit-performance`'s Windows
  kernel-object census (730 characters, none of it replaced by new wording).
  The full text is restored here and the generated catalog regenerated with it.
- **Per-session report: the "Rewrote" block is live.** The eight rewriting
  formatters (bash, biome, eol-normalizer, go, markdown, powershell, ruff,
  typos) now send `data.changed`, which the reference sink already copied to
  the per-session row when present. The observability skill's context renders
  a row per `changed == true` envelope, `_nothing rewritten_` when rows carry
  the key and every value is false, and the no-data line only when no row in
  the session carries it. The suite's per-session fixture carries one
  `changed: true` row and one `changed: false` row, and the case that asserted
  the block empty now asserts the rewritten file is named (#3755).

## [0.42.9]

### Changed

- **audit-install-state:** the deny-listed subtree, IDE lock, cross-review, and dedupe rules state
  the mechanism instead of retelling the audit that motivated them; the evidence-discipline,
  name-scheme, and scope-and-handoff references do the same, and the stale zero-byte
  `AGENTS.md`/`CLAUDE.md` worked example is gone.
- **audit-performance:** the read allowlist explains what the last two entries buy rather than
  which ones are new.
- **audit-skill-visibility:** the fleet-count, scope-entry, and skill-set-divergence rules state
  the mechanism instead of one machine's measured counts.
- **changelog:** the plan phase states the goal instead of four generic planning steps, and the
  classification rubric uses a model placeholder instead of a pinned model name.
- **inventory:** the runtime-resolution rationale describes how a regex-only pass fails instead of
  narrating earlier drafts.
- **known-issues:** the GitHub search step takes whatever authentication the consumer already has,
  and the maintainer to-do list of unintegrated sources is dropped.
- **lanes:** every tracker reference is out of the body, the description, and the reference files;
  the prompt-storage contract is stated in the present tense with `prompt_dir` as its extension
  point; and the
  telemetry-upsert summary points at the script's `--help` header instead of copying it.
- **morning-brief:** the stranded-findings rationale drops its tracker reference.
- **observability:** the compute/privacy/render step names its three references, the Collector
  duplicate-mechanism rule is stated positively, the provisioning issue links are gone, and three
  roadmap notes are replaced by the current boundary.
- **plugins:** the `fleet-state.sh` project-root citation names the resolution rather than a line
  range, the pin-confirmation and marketplace-refresh rules drop their brief citations, and the
  Windows CRLF and `--ids current-project` notes drop their incident tallies and version diffs.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.42.8]

### Fixed

- **`lanes`, `observability`:** the git pre-compute lines moved out of `## Pre-computed context`
  into a "Repository context. Gather first" body section of individual Bash calls, one command per
  call, each `head` bound kept inside its command and a failure read as an unknown value. The
  harness composes a skill's whole pre-compute block into one shell invocation, and a
  worktree-isolated session refuses a git-bearing compound command, which blocked these skills from
  loading inside a worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute
  lines stay where they were.

## [0.42.7]

### Changed

- **Re-verified the `plugins` skill's empirical claims against Claude Code 2.1.261 and
  updated the stamps to match what was actually re-run.** Confirmed unchanged on 2.1.261:
  `update -s project` still writes no committed settings file, re-proved against a real
  version bump rather than a no-op. A throwaway local marketplace served `probe-plugin`
  at `0.1.0`, a project-scope install dirtied the scratch repo's committed
  `.claude/settings.json`, that file was reverted to clean, and the update then advanced
  the `installed_plugins.json` record to `0.1.1` (new `lastUpdated` and `installPath`)
  while `git status` stayed empty; a second `0.1.1` → `0.1.2` cycle hash-compared both
  `.claude/settings.json` and `.claude/settings.local.json` across the update and found
  both unchanged. Also confirmed unchanged: the full
  install/uninstall/enable/disable project-scope write matrix, including the key being
  created when absent and the whole file being re-serialized so sibling keys move;
  `enable -s project` still gating on the merged effective value with the same error
  string and writing nothing when it refuses; `-s project` still keying on the literal
  current directory with no path flag; and `claude plugin --help` still listing no verb
  that reaps an install record by path, with `prune` still a dependency axis. Re-fetched
  the plugins-reference, discover-plugins, and plugin-marketplaces pages plus the
  published plugin-manifest JSON Schema, all unchanged on the claims this skill carries:
  monitors still require a session restart, `userConfig` still has no `enum` type, and
  automatic rename migration still names v2.1.193.
- **Corrected two claims that no longer hold as written.** A bare plugin name no longer
  fails for `claude plugin update` on 2.1.261, so the gotcha now records the change and
  rests the always-use-the-full-id rule on ambiguity across marketplaces rather than on a
  version-specific failure. The `--ids` refusal of `--all` was attributed to Claude Code
  2.1.240; it is `fleet-state.sh`'s own argument guard, and the attribution is now
  corrected rather than restamped.
- **Marked what was not re-run, with reasons, instead of advancing its stamp.** The
  `userConfig` unset-key placeholder probe was attempted and came back inconclusive: in a
  throwaway plugin loaded from a local marketplace, `${CLAUDE_PLUGIN_ROOT}` substituted in
  the rendered skill body while both a set and an unset `userConfig` token stayed literal,
  so the positive control failed and the result cannot distinguish the documented
  behavior from substitution not reaching skill content on that path. The remaining
  discriminator would require writing real user settings, which the probe was not
  permitted to do. Mid-session update path resolution, the `/reload-plugins` warning
  behavior, and the install-summary activation line need an interactive session and were
  not re-run; their documentation was re-fetched and is unchanged. The `claude plugin
  prune` v2.1.121 gate and the `/reload-plugins --force` v2.1.163 gate were not
  re-verified because the current docs state neither version. All of these keep their
  older stamps.
- **Added the manifest requirement that every `userConfig` option carries a `title`.**
  The published schema requires `type`, `title`, and `description`, and `claude plugin
  validate` on 2.1.261 rejects an option that omits `title`. This plugin's own manifest
  already satisfies it.

## [0.42.6]

### Added

- **A per-session hook event log, off by default.** `hooks/session-event-log.sh`
  appends one JSON line per hook event to
  `<session_event_log_dir>/sessions/<session_id>.jsonl` (default root
  `.observability/claude`, project-relative) on every one of the 30 events the
  generated registry marks observable: a fixed spine (`ts`, `session_id`,
  `hook_event_name`, `category`, `status`, `source`, `duration_ms`) plus the
  correlation keys the payload carries (`prompt_id`, `tool_use_id`, `agent_id`,
  `tool_name`, a repo-relative `file_path`, `reason`, `traceparent`). It sources
  no library, reads stdin in bounded 4 KB slices and stops early only when the
  buffer ends in `}`, carries the event name and has balanced braces (the
  Win32 late-EOF stall costs one idle slice, not the read bound; a writer that
  pauses after a nested `}` is read to the bound, never cut short), records a
  file outside the project by its last segment after either separator, and the switch
  `session_event_log_enabled` is read before anything else. Measured on the
  Linux CI host, N = 15: 2.42 ms disabled against a 2.08 ms bare spawn floor,
  4.5 to 5.75 ms enabled on a 2 KB payload, 35.7 ms on a 512 KB `tool_response`.
  `session_event_log_categories` filters by category; `hooks/hook-events.registry.json`
  is generated from a live fetch of the hooks reference by
  `scripts/gen-hook-event-registry.sh`, which also regenerates the producer rows
  in `hooks.json` and excludes `WorktreeCreate`, `MessageDisplay` and `FileChanged`
  (each replaces or holds native behavior when registered).
- **`SessionEnd` retention inside the 1.5 s budget.** `hooks/session-retention.sh`
  keeps a session file when it is among the newest `session_log_keep_sessions`
  (30) OR younger than `session_log_keep_days` (14), in four processes and no
  stdin read (4.3 ms over 40 files, 24 ms over 100 with 70 pruned). With
  `session_log_pre_prune_command` set, doomed files are moved to
  `prune-pending/<epoch>-<pid>/` and the command runs detached with that
  directory as its argument; the set is deleted on the first run after 24 h.
- **`setup apply` writes the root's guard; `retirements.yaml` gains `claude-ops-r001`.**
  The setup skill leaves the check-only carve-out: probe 5 reports the hook log
  root, its containment (checked lexically and physically: a root whose
  existing component is a symlink out of the project, or back to the project
  root, is refused by every hook that writes or deletes under it), and its
  self-ignoring `.gitignore` (`*`), and `apply`
  writes exactly that one file, then reads back the tracked-versus-ignored pair.
  The hooks heal an absent guard on their first write too, so a fresh clone or
  worktree needs no setup run; a guard an operator edited is respected and the
  write refused. The retirement record names the old shared-file location
  (`.claude/observability/hook-events.jsonl`, `migrate`) with a successor that
  appends the old rows under the new root; one eval per record, helper copy
  synced by `scripts/sync-check-retirements.sh`.
- **The observability skill reads the root and reports per session.** Every
  whole-root query reads `sessions/*.jsonl` plus the shared `hook-events.jsonl`
  through one normalizing prelude; `session` (newest file by mtime) and
  `session:<id>` render a per-session report (hooks fired, blocked, rewrote,
  per-hook duration, the event timeline); every report ends with the toggles,
  retention, guard state and stale prune sets in effect, from
  `probe-observability-state.sh --pipeline`. `clean` gains `--hook-root`, removes
  session files untouched for the window, and sweeps stale `prune-pending/`
  sets whether or not the logging switch is on.

### Changed

- **The reference sink routes by session.** `hooks/hook-telemetry-sink.sh` (and
  the repo-local copy) writes under the hook log root: an envelope carrying a
  well-formed `data.session_id` goes to `sessions/<session_id>.jsonl` in the
  spine shape (`source: "envelope"`, a `changed` boolean when a producer sends
  one), any other envelope to the shared `hook-events.jsonl` in the legacy shape
  under its lock. The nine audit hooks now send `data.session_id` (their data
  schemas gain the optional key); the fleet-wide addition is #930's follow-up.
- **`hooks.json`** carries 40 handlers: the nine audit hooks, 30 generated
  producer rows and the retention row (no `timeout`: a plugin cannot raise the
  `SessionEnd` budget and would only lower it).

### Fixed

- **A racing guard heal no longer drops a line.** Two producers on one event
  raced to create the root's `.gitignore`; the second read the empty file the
  first had opened, took it for an operator's, and refused its write (the
  33-parallel-fires case caught 32). An empty guard file is healed like an
  absent one.

## [0.42.5]

### Added

- **`fleet-state.sh --ids <selector> --from <report.json>` projects a selector from a
  report the script already emitted.** `sync` re-reads the full JSON report before
  each mutating step, and every selector is derivable from it, so the separate
  live `--ids` process was paying a second process to re-parse
  `installed_plugins.json`, re-walk the catalog manifests, and re-run `realpath`
  to recompute a block the caller was already holding. `--from` reads no
  Claude Code state file at all and runs the SAME jq projection the live mode
  runs, so the CR-free, TAB-separated output contract is unchanged, which is the
  reason the selector exists instead of a hand-written `jq` at each call site.
  Refused with exit 2 and an EMPTY stdout, so a `< <(…)` consumer can never read
  an error as a plugin id: `--from` with `--all`, `--from` without `--ids`, a
  missing or malformed file, an `--all` envelope (valid JSON that every selector
  projects to nothing, refused by name rather than silently returning an empty
  list), a `--marketplace <name>` disagreeing with the report's own
  `marketplace.name`, and a report that carries the baseline `.marketplace.name`
  and `.installed` fields but not the field the CHOSEN selector reads. That last
  one is per-selector: each selector declares the fields its branch of the
  projection program consumes (only `update-candidates-user` reads
  `catalog_versions`), and a missing or wrong-typed one is exit 2 naming the file
  and the field, because `{"marketplace":{"name":"m"},"installed":[]}` otherwise
  evaluated the absent array with `[]?`, emitted nothing, and exited 0. A
  silently-empty id list read as "nothing to do". A field that is present but
  empty still exits 0 with empty output, so the exit status is a usable
  discriminator. `--marketplace` under `--from` is an optional consistency check,
  never a second read. New regression cases cover per-selector equality with the
  live projection, each rejection's exit code and empty stdout, the incomplete
  and present-but-empty reports, and a projection run with every state file
  absent. (#3728)
- **`sync` writes a per-run journal.** At run start it creates
  `${CLAUDE_PLUGIN_DATA}/plugins-sync/runs/<UTC timestamp>.XXXXXX/` with
  `mktemp -d` (atomically, so two sessions starting in the same UTC second cannot
  share a directory and interleave their snapshots and logs), saves the pre-sweep,
  mid-sweep, and post-sweep `fleet-state.sh` reports there, and appends every
  mutating CLI call and its output to `journal.log`. Step 6 reads the
  `<old>`/`<new>` pairs and the three `divergences[]` snapshots out of those files instead
  of out of conversation, so a sweep of several dozen mutations is no longer one
  context compaction away from being unable to emit its own report, and `converge`
  or a later audit gets a real before-state. This does not reverse the deferred
  `--run-log` finding, it honors its reasoning: the journal is agent-executed shell
  around calls the algorithm already makes, and `fleet-state.sh` stays the
  read-only inspector its own header advertises. The path is substituted in
  `SKILL.md` because `${CLAUDE_PLUGIN_DATA}` resolves in skill content and not in a
  `context/*.md` spoke, which is read raw. (#3728)
- **New spoke `context/sync-install-enable.md` carrying sync Steps 4 and 5.**
  Roughly a hundred lines of install policy branches, the `--setting-sources`
  caveat, the reinstall-recurrence caveat, the normalizer contract,
  `defaultEnabled` precedence, and the project-scope enable-gap suppression
  ordering used to load on every run, and are unreachable when
  `missing_from_user_install` and `missing_from_enabled` are both empty, the
  common case on a current fleet. `sync.md` keeps a pointer with the read
  condition, the same progressive-disclosure pattern the hub already uses for
  `converge.md` and `scope-semantics.md`. The Report template and the
  `install_new` render stay in `SKILL.md`, which documents them as deliberate
  hub-only exceptions. The spoke loads on the FRESH pre-Step-4 re-read's arrays,
  not on Step 1's older report: another session can uninstall a plugin or change
  enable state in between, and a gate keyed on the stale report would skip the
  live pre-install and pre-enable reads the spoke mandates and leave the new gap
  unresolved. Step 4 reuses that re-read; Step 5 still takes its own, because
  Step 4 mutates in between. (#3728)

### Changed

- **`sync.md`'s Step 2 and Step 3 loops project their id lists with `--from`**
  against the report each step already read, rather than launching a second
  `fleet-state.sh`. Each step now shows the redirect that creates its saved
  report, and projects to a file whose exit status is checked before the loop:
  a `--from` rejection is exit 2 with empty stdout, which a `while read` consumer
  cannot tell apart from an empty id list, so the check is what keeps a failed
  projection from being reported as "nothing to do". The mandate to take ids from
  the script and never from a hand-written `jq` is unchanged, and so is every
  selector's output. Cross-file references in `converge.md`, `gotchas.md`, and
  `scope-semantics.md` that named `sync.md` Step 4 or Step 5 now point at the new
  spoke. (#3728)
- **Every `tee`-journaled mutating call captures `rc=${PIPESTATUS[0]}`.** A
  pipeline's own `$?` is `tee`'s status, and `tee` succeeds whenever it can write
  the log, so the documented snippet reported success for a `claude plugin update`
  that failed and never emitted the "Action needed" row the failure earned. The
  capture must be the statement immediately after the pipeline, since any
  intervening command clobbers `PIPESTATUS`. `sync.md`'s "Run journal" section
  carries the one canonical shape; `sync-install-enable.md` points at it for its
  install and enable calls rather than restating it. (#3728)
- **`audit` uses a throwaway `mktemp -d` scratch directory for its reports.**
  `audit` runs the same algorithm, whose steps project with `--from` against a
  saved report, so forbidding it from saving reports at all left it choosing
  between violating its read-only contract and taking exit 2 from `--from` and
  omitting its predictions. It now writes to a scratch directory under
  `${TMPDIR:-${TEMP:-.}}` (never a hardcoded `/tmp`, which is an MSYS mount alias
  on Windows) and removes it when the run ends, so one algorithm serves both
  actions and only `sync` writes the durable journal. (#3728)

## [0.42.4]

### Changed

- **`hooks/skill-usage-audit.sh` reads its kill switch before sourcing the library.**
  `skill_usage_audit_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.42.3]

### Fixed

- **`fleet-state.sh` resolves the default marketplace when the plugin root is
  not under the cache.** Both existing stages key on `installed_plugins.json`
  `installPath` values, and every one of those lives under
  `~/.claude/plugins/cache/<marketplace>/<plugin>/<version>`, so a root loaded
  from a local dev checkout, from `--plugin-dir`, or from the marketplace
  checkout itself matched nothing and the bare (no `--marketplace`) call exited
  1. A third stage now covers that root: a walk up from the running root to the
  filesystem root for a `.claude-plugin/marketplace.json`, whose `.name` is accepted only
  when `known_marketplaces.json` has that key, then a match of the root against
  each known marketplace's `installLocation`. Stages 1 and 2 still run first, so
  cache installs and version skew behave exactly as before, and a root that
  resolves through none of the three still fails loud rather than guessing.
- **The unresolved-default error names the out-of-cache case as its own
  branch.** It previously reported version skew plus an unexpected cache layout,
  which misdiagnosed every root that was never under the cache at all.

  The walk follows ancestors to the filesystem root and stops at the nearest
  manifest, so a plugin nested arbitrarily deep in a monorepo checkout resolves
  like a shallow one; the level cap is a runaway guard, not a depth assumption.

  The suite runs 82 cases, 0 failed, with new cases for a dev-checkout root, a
  dev-checkout root nested five levels below the manifest, an
  `installLocation` root, a manifest naming an unregistered marketplace, and the
  precedence of an `installPath` match over a walk-up manifest naming a
  different registered marketplace; shellcheck is clean at `-S warning`.

## [0.42.2]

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

## [0.42.1]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.42.0]

### Added

- **audit-performance: `kernel_objects`, the host-level floor beneath the four suspects
  (Windows).** A read-only census through `NtQueryObject(ObjectTypesInformation)` and
  `GetPerformanceInfo`: live and high-water counts for Token, Process, Thread, Key, File,
  Section, Event, and EtwRegistration objects, paged and nonpaged pool, system handle,
  process, and thread totals, and uptime. Token leads because a Token object that outlives
  every handle to it is held by a kernel reference, and a leaking driver or service path
  accumulates them for the life of the boot: the host that motivated this carried 3.81M Token
  objects and about 10 GB of paged pool at two days' uptime, every process creation on it cost
  1.4 to 4 s at 7% CPU, and a reboot restored a 14 ms floor (#3715). The section reports
  `objects_per_uptime_second`, a population ratio that names its own bias (it includes the
  boot population and cannot see churn; a 3 s in-run delta read 0/s against a 60 s window's
  15/s, so the no-sleep ratio is the honest engine signal), projects the hours until the leak
  threshold at that ratio, and carries two findings that are not one verdict:
  `token-objects-leaked` alone yields `state_label: token-leak`, while `paged-pool-high` is an
  unattributed pool signal routed to `poolmon`. Off Windows the section says
  `supported: false` with the reason rather than vanishing; the block parser is unit-tested
  against a synthetic x64 layout on every platform, and the end-to-end contract asserts the
  section ships. `known-performance-issues.md` records the signature, the ruled-out causes,
  and the elevated attribution runbook; `SKILL.md` reads the section before the four suspects.
- **`lib/test_spawn_noise.py` proves the lib stands alone in an isolated interpreter.** The
  stand-alone check asserted that the engine's script directory was absent from the current
  process's `sys.path`, which CI's Python lane cannot guarantee: it collects this suite and the
  engine's in one pytest process, and pytest prepends each suite's directory. The check now
  runs in a `python -I` child that proves the exclusion itself before importing, so the suite
  passes wherever it is collected.

## [0.41.14]

### Changed

- **`install_state.py`'s `scan()` aggregates counts with a dict comprehension.**
  The `setdefault` loop it replaces could never reach its already-present
  branch: `counts` starts empty and `count_by_entry` returns unique keys, so
  every iteration took the insert path.
- **`overlap.py`'s quoted-scalar frontmatter branch strips once and drops a
  dead conjunct.** `body.rstrip()` was computed three times, and the `!= ""`
  test guarding it can never matter, since `"".endswith(quote)` is already
  false. The join and split normalization at the return makes the value
  byte-identical in every case.
- **Three suites lose assertion helpers that had no callers.**
  `claude-observability.test.sh` drops `skip_case`, `assert_exit` and
  `assert_file_exists`; `prune-otel-store.test.sh` drops `assert_exit` and
  `assert_file_exists` but keeps `skip_case`, which has eight duckdb-gated
  callers; `check-all.test.sh` drops `skip_case` and `assert_eq`. The formatter
  hook also reflowed two one-line `pass()` definitions and one `case` block's
  labels.

  The Python suites ran 50 and 77 tests and the shell suites 33 and 112 cases,
  with the duckdb cases skipping locally and covered in CI; the pinned ruff
  wrapper is clean.

- **One candidate was reverted rather than shipped:** routing
  `skill-usage-expansion-audit.sh`'s expansion-type extraction through
  `hook::jq_field`. The verifier proved behavior equivalence across every input
  class, and then `strace` measured one added fork per execution, because the
  helper's nested command substitution costs a fork the inline form did not
  pay. This is an always-on PostToolUse hook, and spawn count is the cost
  driver the marketplace hook budget is written against, so the dedup's value
  sits below its price. The reverted commit's own claim of an unchanged spawn
  count was false. The candidate is recorded as a human decision, dedup against
  fork cost, rather than quietly retried.

## [0.41.13]

### Changed

- **`plugins` skill: `fleet-state.sh` computes the whole report in three `jq`
  passes and two batched `realpath` calls instead of one process per catalog
  entry.** The report used to cost 108 `jq`, 78 `realpath`, 23 `mktemp` and
  about 460 subshells for a 74-plugin catalog: one `jq` per manifest to read
  its version, one `realpath` per manifest for the containment check, one
  `mktemp` per `--slurpfile` payload, and a `| tr -d '\r'` pipeline behind
  every `jq`. Measured with `bash -x` and a `$BASHPID`-stamped `PS4` on the
  authoring Windows host: 736 process creations and 17.0 minutes wall for one
  default run, and `sync` calls the script six to eight times. The rewrite
  reads every top-level input in one `jq` (validation, the merged
  `enabledPlugins` context, every marketplace's fields, every recorded
  `projectPath`, and the default marketplace this plugin was installed from,
  matched inside that same `jq` because MSYS rewrites a mount-alias root such
  as `/tmp/...` into the drive-letter spelling the install records carry only
  when it crosses into a native binary's argv), lists a marketplace's entries
  with a second, resolves
  the checkout root and every manifest that exists with one
  `hook::_physical_prime` call, reads each contained manifest with
  `read -d ''`, and composes the block, or the `--ids` projection, with a
  third `jq` whose shell-assembled payload (context, `projectPath` presence,
  manifest text) travels on stdin, never on argv, so the #1336 ceiling stays
  out of reach without a temp file. Carriage returns are stripped by
  parameter expansion in the capture helper, so no `tr` runs. Same output
  bytes for the default run, `--all`, `--marketplaces` and every `--ids`
  selector against the same snapshot of the machine's state; the fail-open
  contract, the containment gate and every error path are unchanged. Three
  new test cases pin the budget: a `--marketplace` report and an `--ids`
  projection each cost at most 12 process creations, and a 2-entry and a
  12-entry catalog cost the same. The static `--argjson` guard now asserts
  zero call sites.

## [0.41.12]

### Changed

- **`restart-consumer.sh` gains four within-file helpers.** One predicate was
  spelled two different ways in `require_gh` and `resolve_target_repo`, which
  must never disagree about whether a run touches the forge; the two spellings
  were checked against each other over a 47-row truth table and agree on every
  row, and across the whole reachable domain all three forms agree. A
  lock-directory removal duplicated in two places becomes one helper, verified
  over 14 filesystem states plus four unprivileged permission cases. Two readers
  that differed only in filename become one, compared against both originals
  over 50 inputs including missing, empty, CRLF, leading-zero, huge, directory
  and unreadable cases. A three-line report header duplicated between the
  lock-skipped tick and a full run becomes one call.
- **`telemetry-upsert.sh` replaces five copy-pasted argument guards** with one
  helper. It is deliberately argc-based rather than emptiness-based, so an empty
  marker still fails on the marker regex rather than reporting a missing value;
  a mutant that switches to an emptiness check diverges exactly there.
- **`machine-behavior.sh` renames a top-level loop variable** whose old name
  implied a `local` it could not have, and `lane-launcher.sh` rewrites one
  comment into the present tense, which is the accurate tense: the pre-move lane
  layout is not history but a live path the config resolver still reads under a
  deprecation warning.

  A 73-case differential over both revisions, comparing stdout, stderr, exit
  code, the lock file tree, the ledger and the launcher argv log, found zero
  divergences; seven mutants confirm it discriminates. Suites are unchanged at
  213, 26, 24, 153 and 91.

## [0.41.11]

### Changed

- **`overlap.py` uses `Path.cwd()` and drops the import it needed only for
  that.** These are the same expression rather than merely equivalent ones:
  CPython 3.11's pathlib defines `cwd` as `cls(os.getcwd())`, and the file pins
  a 3.11 minimum. An AST scan covering every import form, aliases, `del`,
  `Global`/`Nonlocal` and every string constant found exactly two references to
  the dropped name, and the file contains no dynamic-import or reflection
  surface that could reach it. A 496-pair differential across four repository
  shapes, seven working directories including two symlinked ones, and every
  subcommand and flag, comparing exit code, both streams and a hash of the
  resulting file tree, found zero divergences; eleven mutants confirm the corpus
  discriminates, with the control that re-injects the original expression
  correctly surviving.
- **`test_install_state.py` uses one import form for one module.** The
  module-level import was already present ten lines above the call site, and the
  same-plugin sibling suite already spells it this way. The changed line was
  shown to execute by a line-level trace naming the three tests that reach it.

## [0.41.10]

### Changed

- **`hook-failure-audit.sh` reads its three class flags from one `jq` process
  instead of three.** `HAS_LAUNCH`, `HAS_AMBIGUOUS` and `HAS_COMPLETED` came from
  three separate invocations over the same document; they now arrive as one
  TSV line through a single `read`. A `jq` spawn costs roughly 140 ms of `fork()`
  emulation on Windows Git Bash and this is an always-on Stop hook, so the two
  saved spawns are on a hot path. Measured with `strace`: three clone/execve
  pairs before, one after. Verified equivalent over 23 payloads including zeros,
  missing keys, nulls, very large and non-integer values, string-typed counts,
  strings containing tab, newline, CR and backslash, and four malformed-document
  shapes; all agree, including every error path.
- **Three audit hooks trade history narration for present-tense rationale.**
  `tool-failure-audit.sh`, `permission-denied-audit.sh` and
  `instructions-loaded-audit.sh` each described how their current single-`jq`
  read differs from a two-`jq` shape that no longer exists. The rewrite also
  corrects a factual error: the old text claimed an unparsable payload yields
  rc 1, where the helper actually returns rc 2.

## [0.41.9]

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

## [0.41.8]

### Changed

- **Skill-listing entries for `audit-performance`, `audit-skill-visibility`, and
  `audit-native-overlap` tightened.** These three were the marketplace's first, second, and
  seventh largest listing entries. Each description now drops mechanism narration (the suspect
  labels, the verdict enumeration, the budget-drop explanation) while keeping every quoted trigger
  phrase and every `Not for` disambiguation. Claude Code truncates the combined `description` and
  `when_to_use` text at 1,536 characters in the skill listing, and the shared listing budget scales
  at 1% of the model's context window, so every character an entry spends is a character another
  skill's description cannot. Hook-performance program, phase 6 (skill listing budget).

## [0.41.7]

### Changed

- **The audit-hook table records why each row earns its spawn.** A new column states the reason
  per row: event rarity for StopFailure, ConfigChange, PermissionDenied and PreCompact; matcher
  scoping for the PostToolUse, UserPromptExpansion and PostToolUseFailure rows; and, for the Stop
  row, that it is the only per-turn registration and the sole surface for a hook that failed to
  launch while its guarded tool call proceeded.
- **The InstructionsLoaded row records why it carries no matcher.** That event's matcher selects on
  load reason, and `instructions-loaded-audit.sh` passes every reason through verbatim into its
  subject, so scoping to the full documented set would skip nothing and would drop any reason a
  later release adds. Scoping below that set is worse: the only reason worth excluding for cost is
  `session_start`, which the script already drops at write time behind
  `instructions_loaded_audit_log_session_start`, so a matcher excluding it would leave that option
  switched on but unable to log anything. Documentation only; no hook, script or registration
  changed.

## [0.41.6]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.41.5]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.41.4]

### Changed

- `setup` is check-only: the no-op `apply` action is dropped per PLUGIN-PHILOSOPHY's Check-only carve-out, and its reconfiguration guidance is now printed by `check` (#3583, customization-consistency Phase 1b).

## [0.41.3]

### Fixed

- **`lib/state-key.sh` now exits 2 when neither `sha256sum` nor `shasum` is on PATH, and prints no key.** The helper's `exit 2` ran inside a command substitution, so a host without either digest tool continued and printed a malformed key at exit 0. Synced from the canonical `claude-config` copy via `scripts/sync-state-key.sh`.

## [0.41.2]

### Fixed

- **`known-issues`: `check-all.sh` processes a final snapshot row without a trailing newline.**
  The while-read loop over `registry-snapshot.tsv` dropped the last row when the file had no
  trailing newline, because `read` returns non-zero on that final partial read. The loop now
  uses `|| [[ -n "$number" ]]` so that row still runs, and the progress total uses `grep -c ''`
  so `[n/total]` counts it too.

## [0.41.1]

### Added

- **`lib/spawn_noise.py` gains `is_measurable()` and `percentile_floor()`.** `is_measurable()` turns
  a spawn-noise summary into a verdict on whether a WALL-CLOCK claim may be reported from this host,
  reading the `findings` list rather than `spread_ratio` alone so the two-part bimodal predicate is
  preserved. `percentile_floor()` returns `1/(1-p)`, the only sample-count constraint the
  benchmarking literature actually grounds. `claude-ops` calls neither; both exist for the
  `performance` plugin, which now carries this file as a registered cross-plugin cluster
  (`scripts/sync-spawn-noise.sh`, CI lane `spawn-noise-sync`) so the bimodal threshold keeps exactly
  one home. Adding them here rather than only in the consumer is what byte-identical cluster copies
  require.
- **Lib tests for both.** The measurability test asserts the quiet-host and contended-host arms
  produce DIFFERENT verdicts as a first-class check, not merely that each produced its expected
  value: a refusal that fires on every host refuses nothing.

## [0.41.0]

### Added

- **`marketplace-plugin` native class with its own registry lane** ("First-party
  marketplace plugins") in the native-overlap engine, so overlap verdicts against
  a first-party marketplace plugin's skill validate and render instead of failing
  the closed class enum. A class/lane invariant test now asserts every native
  class has a lane, closing the silent-vanish path where a valid row rendered
  into no lane.
- **`upstream-source` observation class** for evidence read from an upstream
  repository's pinned source. Validation requires the observation detail to name
  the upstream commit (8+ hex characters), keeping such rows re-derivable when
  their recheck triggers fire.
- **Second parity token for marketplace-plugin rows** ("installed from its
  marketplace"): a baked description phrase for that class carries it, and the
  reverse-parity scan now keys on both tokens per class, so suggest-install
  routing lines stay traceable to store rows exactly as native gates do.
- **`self-check --upstream-sha` advisory check**, mirroring `--cli-version`:
  upstream-source rows' recorded commits are compared against the given SHA
  (prefix match in either direction), and without the flag the comparison is
  reported as not locally decidable. A malformed value (anything but an 8-40
  character hex prefix) is reported as unchecked rather than silently matching
  everything. Degraded, never broken.

## [0.40.0]

### Changed

- **`lanes` state moved into a reserved `lanes/` concern home.** The lane config
  and the lane prompt files sat as bare files at the memory root:
  `<repo>/.work/lanes.json` plus `prompt_dir` defaulting to `.work`. That is
  outside the reserved-name roster and outside the slice model the topic-docs
  contract defines, and it was the contract's clearest live violation. The
  defaults are now `<repo>/.work/lanes/lanes.json` and a `prompt_dir` of
  `.work/lanes`, inside a reserved first-level concern name. `lane-launcher.sh`,
  `restart-consumer.sh`, and the `probe-lane-config.sh` line that feeds the
  skill's pre-computed context all move together, so the path the skill reports
  is the path the launcher opens.
- **A checkout that has not migrated keeps working, loudly.** When the `lanes/`
  home holds no config and the pre-move `<repo>/.work/lanes.json` exists, that
  file is read and a one-line deprecation warning names the move. Only the
  DEFAULT falls back: `--config` and `$CLAUDE_OPS_LANES_CONFIG` are still used
  verbatim, so the escape hatch keeps meaning what it says and a config kept
  outside the memory root fails loudly rather than resolving to a leftover file.
  A config resolved at the pre-move path also keeps the pre-move `prompt_dir`
  default (`.work`), because a config that never named one would otherwise start
  looking one directory deeper than it left its prompts and skip every lane with
  "prompt file not found". Warning rather than failing is deliberate on both
  scripts: an operator whose lanes ran this morning must not have `start` exit
  `4` on them, and the restart consumer runs unattended on an OS schedule, where
  a hard failure would stop honoring restart requests into a log nobody reads.
  The fallback is temporary; move both into `.work/lanes/` to clear the warning.
- **The `.work` root is documented as a hardcoded carve-out.** The launcher does
  not resolve the topic-docs `memory_dir` setting, because it runs as an
  operator script outside any session that could resolve one. A consumer that
  has repointed `memory_dir` passes `--config` or sets
  `$CLAUDE_OPS_LANES_CONFIG`. SKILL.md and `context/config.md` now say so rather
  than leaving it inferable from the source.
- **The prompt-home note stays honest.** The move settles WHERE the prompts sit,
  not whether they travel: the memory root is session-local, so a fresh machine
  still starts with no prompts. The gotcha and the config contract now separate
  the sanctioned placement (settled here) from the durable cross-machine home
  (still #480's job) instead of letting the reserved name read as the fix.

## [0.39.2]

### Changed

- **`audit-performance`: moved the spawn-noise characterization into `lib/spawn_noise.py`.**
  `summarize_spawn_samples`, `spawn_probe`, and the `NOOP_SPAWN` / `SPAWN_SAMPLES` /
  `SLOW_SPAWN_FLOOR_MS` / `BIMODAL_SPREAD_RATIO` constants now live in a plugin-level lib that the
  engine imports and re-exports. Behavior is unchanged and the engine's surface is unchanged: the
  45 existing tests, including the six that exercise the bimodal predicate, pass untouched.
  The move exists so the incoming `performance` plugin can consume the same characterization
  instead of re-deriving it, keeping the bimodal threshold in exactly one place. Preparing #3530.

## [0.39.1]

### Fixed

- **`audit-native-overlap`: the upstream-claims table no longer asserts the
  documented drop order as fact.** Its row stated name-only degradation goes
  "least-invoked-first", sourced to the skills page, with "the drop order
  changes" as its own recheck trigger. That trigger has fired: 0.39.0 established
  from the shipped binary that the order is a decay-weighted score followed by a
  greedy first-fit walk, and that the documented order is wrong rather than
  merely imprecise. The row now records both what the docs say and what the
  binary does, points at `audit-skill-visibility/reference/listing-scorer.md` for
  the mechanism, and carries a trigger that watches the binary rather than only
  the page. Found by a post-merge verifier sweeping for the stale wording.
- **`audit-native-overlap`: the OPERATIVE drop-order instruction is corrected
  too.** The Budget exposure guidance separately told the model that descriptions
  are dropped "starting with the least-invoked skills". That is the line the
  skill acts on when characterizing an over-budget fleet, so correcting only the
  claims row above would have left the false mechanism live and made the two
  sections contradict each other. It now says lowest-score-first and states that
  raw invocation count is not the exposure ranking and that description length
  matters. The only surviving "least-invoked" string in the file is the claims
  row quoting what the docs say, which is that row's purpose.

## [0.39.0]

### Fixed

- **`audit-skill-visibility`'s starvation band now carries a usage signal.**
  `compute_listing` sorted on a `usage_score` that only the test fixtures ever
  set: the live collector builds its denominator from a filesystem walk, and
  usage events were joined afterwards, so every real run scored zero and the band
  fell through to its alphabetical tiebreaker while presenting itself as
  usage-informed. On this machine that ranked `adhd:clarify` (1 use) as first to
  lose its description and `work-items:triage` (99 uses) as among the safest.
  Scores are now computed before the listing is built.
- **Truncation is modeled as the greedy first-fit walk the product runs, not a
  score-ordered prefix.** The product's grant loop has no early exit, so it walks
  every competing entry with a running description budget and a cheap low-scored
  description can be granted after an expensive higher-scored one was refused.
  Description length is therefore a second ranking input. The budget itself is
  computed forward from a floor, `budget - V`, where V is what the listing costs
  before any description is granted; deriving it from the overflow put the
  grant boundary in the wrong place. Ties keep catalog order rather than
  alphabetical, matching the product's stable sort, which decides the entire
  ordering when nothing is scored.
- **Usage recorded under a skill's bare leaf no longer vanishes.** Events were
  looked up by qualified `<plugin>:<leaf>` name only, while the stores hold both
  that key and the bare leaf as separate rows, so the bare row was discarded with
  nothing saying so. `source-control:babysit-prs` reported 97 invocations against
  an actual 475. A bare key is now attributed when exactly one skill owns that
  leaf, and withheld with its candidates when more than one does.

### Added

- **The listing scorer is mirrored rather than guessed at.** `listing_score`
  implements `usageCount * max(0.5 ** (daysSinceUse / 7), 0.1)`, recovered from
  Claude Code 2.1.251 and carrying a verification stamp with its basis and
  recheck trigger. The ordering is decay-weighted, so "least invoked" was never
  the right description of it: a heavily used but stale skill can rank below a
  lightly used fresh one. Evidence in
  `skills/audit-skill-visibility/reference/listing-scorer.md`, with the counters' own
  semantics and their seeding and throttle traps in the companion
  `reference/usage-counters.md`.
- **`listing.score_basis`, so an unscored band admits it.** When no usage
  survives to weigh, the order is catalog order and nothing more; the basis reads
  `unscored` and competing rows carry `confidence: "unscored"` rather than
  borrowing `inferential`, which claims more than the data supports. The basis is
  decided over the CONTENDERS, not the whole denominator: an exempt skill
  carrying real usage must not label a contest whose every entrant is at zero.
  The markdown report renders the distinction too, rather than describing an
  unranked order as a likelihood band.

## [0.38.23]

### Fixed

- **`observability`: dispatch prose no longer carries a `$1` placeholder.** The action-vs-scope
  step read "If `$1 == "clean"`". Skill argument substitution rewrites `$<digit>` placeholders
  anywhere in a skill body, and the indexing is 0-based, so `$1` names the second argument and
  was rewritten to its value whenever the skill was invoked with two or more arguments. The step
  now names the first argument in prose.

## [0.38.22]

### Changed

- **`audit-skill-visibility`: stamped the listing-mechanism restatements.** The SKILL.md
  starvation-loop paragraph asserted `skillListingBudgetFraction` (0.01) and the
  least-invoked-first drop order as "documented" without naming where; it now cites the owning
  settings and skills pages with a verified date (2026-08-31) and a divergence trigger. The
  `ListingConfig` docstring in `audit_skill_visibility.py` carries the same four-part record for
  its encoded defaults. Per the marketplace's upstream-drift convention; found in the
  frontmatter-alignment sweep.

## [0.38.21]

### Changed

- **One fewer spawn per Stop turn in `hook-failure-audit.sh`.** The hook now
  short-circuits before its summary jq spawn when the grep pre-filter matched
  nothing (the empty case previously produced `[]` and the same silent exit 0).
  Adversarial payload probes byte-identical across all paths; suite 88/88.
  (An analogous jq_fields consolidation in the two skill-usage hooks was
  attempted, refuted by differential testing on pathological payloads, and
  reverted, recorded in the sweep report rather than shipped.)
- **restart-consumer.sh declares five formerly implicit globals `local` to
  `process_lane`** (no post-return reader exists; full caller-graph and trap
  audit) and drops two `${lock_rc:-0}` defaults dominated by an unconditional
  assignment. `morning-brief.sh` declares its `read -ra` scratch array local;
  two misplaced test assertions moved to the section whose fixture they read.
- **install_state.py** renames the unused `os.walk` dirnames slot to
  `_dirnames`, matching the file's own convention.

## [0.38.20]

### Changed

- **Behavior-preserving simplification sweep (batch-simplify).** `lanes`'s machine-behavior.sh
  drops the WT_COUNT parallel counter (its two reads use `${#WT_LINES[@]}` directly, matching the
  file's existing WANT_PLUGINS idiom); `observability`'s claude-observability.test.sh collapses two
  case-based substring checks into the suite's own `assert_contains` helper. Both refutation-verified
  (counter/array divergence structurally impossible; 26/26 and 33/33 suite checks byte-identical
  old-vs-new including a glob-metacharacter probe matrix).

## [0.38.19]

### Changed

- **Vendored `hook-utils.sh` gained `hook::repo_relative_path`.** The shared lib
  now owns the repo-relative path computation twelve sibling hooks had each
  hand-copied, together with the absolute-path degrade only four of those twelve
  copies carried (#1133). This plugin's hooks do not call it; the copy is bumped
  because `scripts/sync-hook-utils.sh` keeps every carrying plugin
  byte-identical.

## [0.38.18]

### Fixed

- **`observability`: the repo-slug failure token collided with real data.** 0.38.17 made the
  `unknown` fallback reachable. It stayed ambiguous: a repository whose toplevel directory is
  literally named `unknown` rendered the same string as a `git rev-parse` that failed, so the
  reader could not tell a working probe from a broken one. Verified by execution, both states
  rendered `unknown` byte for byte. The failure case now renders `(git toplevel unavailable)`,
  matching the parenthesized convention the rest of the fleet's probes use, which no directory name
  in practice collides with. A repository named `unknown` still renders `unknown`, now
  unambiguously. Nothing in the plugin reads the injected value, so no consumer changes. The skill
  declares no `allowed-tools`, so no grant changed. LIVE and PRE-EXISTING. Minor.

## [0.38.17]

### Fixed

- **`observability`: the repo-slug probe's `unknown` fallback could not render.** The probe was
  `git rev-parse --show-toplevel 2>/dev/null | sed 's|.*/||' || echo "unknown"`. `sed` exits 0 even
  when `git rev-parse` failed, so running the skill outside a git work tree rendered an empty slug
  rather than `unknown`, and every report line keyed to the slug lost its label silently. Verified
  by execution: run from `/tmp` the old shape rendered `[]` and the new one renders `[unknown]`;
  run from this repository both render `claude-code-plugins`. The probe now leads with
  `git rev-parse --show-toplevel >/dev/null 2>&1 &&`. The skill declares no `allowed-tools`, so no
  grant changed.

## [0.38.16]

### Changed

- **`setup`: repaired a comma splice in the headless-reconfigure caveat.** An em-dash purge had
  fused two sentences, leaving "Re-verify before relying on it outside those conditions, a
  `sensitive` option, or `project`/`local` scope, were not covered", whose subject and verb no
  longer agree. Now two sentences. Whole-repo extract-ssot sweep.

## [0.38.15]

### Changed

- **Grammar repaired where the em-dash purge left a sentence broken.** `skills/lanes/SKILL.md`, `skills/plugins/SKILL.md`. The #2891 substitution replaced a dash without restructuring the sentence, leaving a verbless fragment or a comma splice. Wording only; no rule changed.
- **Authoring-doctrine pass over `README.md`, `skills/lanes/context/restart-consumer.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.38.14]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.38.13]

### Changed

- **Behavior-preserving simplification sweep (batch-simplify).** `inventory`'s inventory.py
  hoists the duplicated `candidate_binaries()` call into one reused snapshot and normalizes a
  docstring's em dashes to the file's hyphen idiom (plus formatter-hook layout churn, AST-verified
  neutral); `plugins`'s normalize-enabled-plugins.sh drops a dead `shellcheck disable=SC2064`
  directive above a single-quoted trap. Emitted JSON, exit codes, and suite assertions unchanged;
  refutation-verified byte-identical on smoke runs.

## [0.38.12]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** Removed zero-information comments:
  restatement subcommand labels and name-restating docstrings in `known-issues`'s
  `registry_manager.py`, and a dead plan reference ("Item 2") in `lanes`'s `lane-launcher.sh`.
  No behavior change; `registry_manager.py` also picked up the pinned formatter's canonical layout.

## [0.38.11]

### Changed

- **`observability`'s operator-setup leaves are one hop from the hub.** The context ladder gained
  direct conditioned rows for operator-setup-collector-daemon.md, operator-setup-retention.md, and
  operator-setup-emission-privacy.md, previously reachable only through intermediate spokes; the
  363-line plugin README gained a `## Contents` index. Behavior unchanged. Progressive-disclosure
  audit, deep-nesting and missing-toc treatments.

## [0.38.10]

### Changed

- **`audit-install-state` surfaces table caught up to the current `claude-directory` docs** (verified 2026-08-26): adds the swept `uploads/<session>/`, `feedback/drafts/` (shorter-of-two-windows retention), and `usage-data/` rows, and splits `image-cache/` from `paste-cache/` to record its distinct all-other-sessions sweep rule, which the skill's `age-exceeds-window` reasoning depends on.
- **`observability` read-routing retention summary became a pointer** at `operator-setup-retention.md#retention-knobs` instead of a duplicated defaults table. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.38.9]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.38.8]

### Changed

- **`changelog` and `plugins` carry a `Reference index. Load on demand` table**, one load condition
  per spoke, instead of a `## Cross-references` bullet list that named only contents. `lanes`'
  `context/refresh.md` pointer now names the situation that sends you there (a merged fix to a
  plugin a running lane uses). The `changelog` index also claimed its body carries only `apply`,
  which a section three lines above the table contradicts; corrected. Docs-hygiene sweep,
  L2-progressive-disclosure.

  `morning-brief` and `observability` were audited and **declined**: neither `## Cross-references`
  section points at an on-demand file at all. `morning-brief` ships no `context/` or `reference/`
  directory, so there is no spoke to attach a condition to, and `observability`'s real spoke index
  is its `## Context ladder (read on demand)` section, already one of the three shapes this
  remediation copies.

## [0.38.7]

### Changed

- **Four `audit-install-state` pointers front-load their subject.** Each phase section closed with a
  bare `See <link>.`, so the term a reader matches on arrived only inside the filename. Each now
  leads with what following the pointer gets you. Docs-hygiene sweep, L7-write-for-agents.
- **Two README parentheticals repaired, and the `audit-performance` cell is scannable.** Both
  parentheticals ended a sentence inside themselves. The `audit-performance` skills-table cell named
  its four suspects across a 100-word sentence; it now names them plainly and leaves the per-suspect
  evidence and verdict routing to the skill body, which already documents both. Docs-hygiene sweep,
  L8-write-for-humans.

## [0.38.6]

### Changed

- **known-issues: `context/issue-templates.md` is a pointer, not a snapshot (docs-hygiene repo
  sweep, L1-derivability).** The file carried a 2026-03-29 copy of
  `anthropics/claude-code/.github/ISSUE_TEMPLATE/` with no regeneration path and no recorded
  recheck trigger, while `context/action-create.md` told its only reader twice never to trust it.
  Templates that change without notice cannot be cached honestly, so the body now names the live
  source, the `gh api` command that fetches it, and `action-create.md` as owner of the fetch
  protocol. The one fact that was local rather than copied stays: resolve the regression field from
  the registry's last known working state when the issue reached `create` through
  `/claude-ops:known-issues search`. Both `action-create.md` citations were reworded, since they
  described a snapshot that no longer exists.

## [0.38.5]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Hooks: the
  duplicated 44-line skill-usage second-store block in `skill-usage-audit.sh` and
  `skill-usage-expansion-audit.sh` is extracted into a shared
  `claude_ops::record_skill_use` in `claude-ops-paths.sh` (notice strings, JSONL key order,
  and marker keys byte-identical; a proposed `hook::jq_fields` fold in the same hooks was
  refuted by the run's verifier on degenerate-envelope semantics and NOT shipped). Skills:
  11 redundant local imports removed from `audit-skill-visibility` scripts and a dead
  truncate from `known-issues/check-all.sh`; `observability/clean.sh`'s twice-repeated
  GNU/BSD date-cutoff block deduplicated into `cutoff_iso_days_ago()` with its stale
  "Two layers" header corrected; `morning-brief.sh`'s help header gains the implemented but
  undocumented `--merged-json` line. All 11 hook suites plus the skill suites green;
  independent refutation passes on every shipped change.

## [0.38.4]

### Added

- **audit-native-overlap: `export` builtin-command candidate pair.** `reference/canonical-pairs.json`
  gains the `export` x `session-flow:clean-stop` candidate backing the human-gated row recorded in
  `docs/native-surfaces/records.json` (export-session-flow Brief, #3355). Candidate only; the
  verdict lives in the store, per this skill's own machinery.

## [0.38.3]

### Changed

- **Instruction-surface de-slop (#2891, claude-ops cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.
  The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  Fenced report templates and N/A table cells keep their em dashes.

## [0.38.2]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.38.1]

### Fixed

- **`plugins sync` now alphabetizes user-scope `enabledPlugins` after it installs anything.**
  Claude Code's settings writer appends each new key at the end of the map, so every sync that
  installed a catalog plugin left a visibly unsorted tail that never self-healed and churned
  diffs for anyone whose `~/.claude/settings.json` is managed. There is no `claude plugin` verb
  that reorders the map. After Step 4 installs at least one plugin, `sync` runs
  `normalize-enabled-plugins.sh` against the user-scope file only: a strict key reorder (values
  byte-identical), reported on the new `Normalized:` row, and refused loudly on permission
  denial, unreadable JSON, or a semantic diff. Project-scope maps are inspected and reported,
  never rewritten. `converge` remains the only action that may touch committed settings.
  The semantic-diff guard uses `jq -e` so a false comparison actually aborts; the write
  is a sibling tempfile + `mv` so a crash cannot truncate settings; compact and CRLF
  inputs keep that shape instead of being pretty-printed to two-space JSON.

## [0.38.0]

### Added

- **`audit-performance` gains a fourth suspect: the fan-out layer.** The engine measured what an
  installation accumulates, which version it runs, and how many components it carries, but
  nothing about what the machine pays per process spawn. That left hooks, the statusline,
  subagent concurrency ceilings, and orphan attribution entirely invisible, so an audit could
  clear every suspect it knew about while the real cause went unreported. A new `fan_out` report
  section carries five probes:
  - **`spawn_cost`**: a trivial no-op spawn timed repeatedly and reduced to min, median, and max,
    each reading labeled with the concurrent-process load at sample time. The floor moves with
    load, so an unlabeled single number invites the wrong conclusion; a wide spread whose slow
    mode is itself slow is reported as the contention signature rather than as noise.
  - **`hooks`**: every hook that will fire, resolved across `settings.json`, an optional
    project-scope settings file, and each enabled plugin's `hooks.json`, bucketed into
    per-tool-call and per-turn. Per-turn hooks are what make a long conversation degrade and are
    the bucket most audits never look at. Invocation shapes that cost extra process creations,
    the `Git\bin\bash.exe` wrapper and any nested-shell command line, are named per hook.
  - **`statusline`**: the configured command and refresh interval, reported and never rendered.
  - **`config_liveness`**: the settings file's mtime against each running session's start time.
    Plugin enablement is read at startup, so a toggle no running session has loaded does not
    describe the running state, and reporting it as though it did is how a confidently incorrect
    diagnosis gets written.
  - **`concurrency_ceilings`**: effective subagent concurrency and spawn depth against their
    documented defaults, with a variable that is set but undocumented upstream reported as such.
    Carries the trap that these flags are read through a truthiness test on the raw string, where
    `"0"` is truthy, so setting one to 0 is a silent no-op and only absence disables it.

### Changed

- **`audit-performance` orphan attribution resolves parent liveness instead of convicting on
  age.** A long-lived process with a live parent is working software, and age alone routes it to
  a kill. Each candidate now reports `parent_alive`, guarded against PID reuse by comparing start
  times, with an unreadable parent left `unknown` rather than guessed. Attribution is scoped to
  the shells, console hosts, and runtimes the fan-out layer spawns, because a top-level
  application normally outlives its launcher and is not debris for having done so. A second
  process sample taken seconds after the first separates accumulation from churn, which look
  identical in one sample and mean opposite things.
- **`audit-performance` process collection now carries pid, parent pid, and start time.**
  `tasklist` supplies none of the last two and three of the new probes depend on them,
  so the Windows collector reads the toolhelp snapshot and process times through `ctypes` and the
  POSIX collector reads `ps` elapsed time. Standard library only, as before.
- **`audit-performance`'s content-read allowlist widens to four non-secret config files** and is
  now enforced in code rather than only in prose: `settings.json`, `.last-cleanup`, a plugin's
  `hooks/hooks.json`, and `plugins/installed_plugins.json`. The last two are what make hook
  enumeration possible; both hold event, matcher, command, and install-path strings and no
  credential material. `~/.claude.json` values and `history.jsonl` contents remain closed.
- **`audit-performance` states that it never executes a discovered hook or statusline command.**
  Timing a hook by running it is the obvious way to attribute per-hook cost and is the one move
  the skill refuses: a hook is third-party code with arbitrary side effects, so running one would
  turn a read-only capture into a mutation. The engine supplies the enumeration and the spawn
  baseline; attribution is the operator's deliberate step.
- **`audit-performance` gains flags for a machine too contended to finish a full pass.**
  `--project-dir` counts project-scope hooks, `--subprocess-timeout` raises a per-probe bound the
  default of 20 s cannot always meet under a storm, and `--spawn-samples`, `--population-gap`,
  and `--skip-fan-out` trade coverage for wall-clock time. A probe that times out is recorded as
  a finding rather than dropped.
- **`audit-performance`'s bundled reference records the fan-out mechanisms and the causes tested
  and cleared.** A plausible cause ruled out by measurement is a finding, and antivirus,
  third-party EDR, the filesystem, and the shell have each looked like the cause and been wrong.
  The reference also carries the measurement method (monotonic in-process clock, bracket rather
  than single-sample, verify config is live before attributing cost to it) and states that every
  timing in it is CLI-only, with desktop coverage unmeasured.

### Fixed

- **`audit-performance` ships its first tests.** The engine had none, so a change to it was
  unguarded. 45 unit cases cover each fan-out classifier against fixtures carrying the defect it
  must catch, plus an end-to-end contract asserting the shipped report actually contains the
  fan-out section, because asserting that the audit runs is not the same as asserting that it
  sees the layer.

## [0.37.5]

### Changed

- **Instruction-surface de-slop (#2891, shard 8).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.
  Fenced report and protocol templates keep their original punctuation. Review follow-up
  restored sentence-initial capitals after period splits and reconnected the lanes
  refresh fallback prohibition to its `context/refresh.md` subject.

## [0.37.4]

### Fixed

- **`plugins` converge templates now pass `--keep-data` on every uninstall
  (#3238).** The consolidation recipe
  `claude plugin uninstall <id> -s project` (and the `cd` form that targets
  `scopes[].projectPath`) removes a scope pin, never a plugin's
  `${CLAUDE_PLUGIN_DATA}` directory. Omitting `--keep-data` deletes that
  directory whenever the removed scope is the plugin's last remaining one. The
  per-plugin confirm can still route to a divergence with no user-scope entry,
  and state is re-read per mutation, so that last-scope window is real. The
  templates now carry `--keep-data` on `uninstall` only; `update` has no such
  flag.

## [0.37.1]

### Changed

- **`known-issues`: cross-references follow the `bug-report` → `bugs` plugin rename.** The
  composition section and evals now name `/bugs:write` and "the `bugs` plugin". Wording only,
  no behavior change.

## [0.37.0]

### Added

- **`audit-native-overlap`: a twelfth skill that maps native Claude Code surfaces against this
  repository's own components.** Claude Code's surface moves every week, and a skill written when
  no bundled equivalent existed can wake up duplicating one with nothing in the product saying so:
  plugin skills are namespaced, so a native surface never shadows ours and the collision is silent.
  The model then picks between two overlapping capabilities from descriptions alone.

  Bare invocation is a read-only report per the `audit` verb contract: overlap candidates with
  evidence, the detection integrity floors carried through, and a shared-listing-budget exposure
  section composed from `skill-quality` when that plugin is installed. Mutation sits behind an
  explicit apply step and never runs on bare invocation.

  Detection names its two sources rather than blurring them: the native side is the sibling
  `inventory` extractor's JSON, consumed with a `schema == 1` assertion and a presence check on
  every key read (`builtin_commands`, `bundled_skills`, `plugin_backed`, `integrity`), because the
  extractor's integrity block guards extraction drift and not its own key names. A missing key is
  reported as broken rather than read as an empty surface. The target side is the skill's own scan
  of the audited repository's plugin tree, since the extractor scans installed trees, which are not
  necessarily the repo in front of you.

  Verdicts come from a five-value enum (`prefer-native`, `prefer-ours`, `complementary`,
  `superseded`, `defer`) with no blanket preference rule, and every one of them is a human's: a run
  recommends and reports, never records. Session-provided (cloud) surfaces stay observation-only.
  One environment's roster on one day is not a basis for a routing line shipped to consumers.

  Ships `overlap.py` (Python 3.11+, stdlib only) with `detect`, `generate`, and `self-check`
  subcommands on a 0 ok / 1 broken / 3 degraded exit contract, matching the sibling extractor rather
  than the repo's shell gates, plus a 38-case `unittest` suite and its wrapper. The self-check's
  scope is what is locally decidable: store schema and row well-formedness, per-row recheck-trigger
  presence including a bare-date rejection, store-to-view drift, and direction-sensitive baked-line
  parity: every baked line traces to a store row, while a row without a baked line is legal
  pending-sweep state. Whether an upstream event actually *fired* is a session act, not a gate's.

- **A presence-gated `doctor` reference on `audit-install-state`.** Its description gains one clause
  carrying the canonical gate token, the provenance class, and the routing split, and its body gains
  a `## Boundary` section naming the surface, its mutation gate (bundled `doctor` fixes; this skill
  is report-only, so it never chains into a fix on the user's behalf), and the sibling that owns the
  timed slowness lane. No static availability claim anywhere: bundled surfaces are gated on
  settings and environment, plan, platform, and host surface, so a session where `doctor` does not
  resolve is an ordinary session.

## [0.36.1]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.36.0]

Remediates the `claude-ops:plugins` post-use audit of the `sync` action (#3112). Every claim about
CLI behavior added or changed below was verified on **Claude Code 2.1.240**.

### Added

- **Catalog-version pre-filter for the Step 3 user-scope sweep.** `marketplace.json` entries carry
  no version, which is why Step 3 previously called `claude plugin update` for *every* user-scope
  install and let the CLI no-op. Each plugin's version does exist in the marketplace checkout, at
  `<installLocation>/<entry.source>/.claude-plugin/plugin.json`, readable with no network call and
  no CLI invocation. `fleet-state.sh` now exposes it as `catalog_versions`, and a new
  `--ids update-candidates-user` selector withholds only ids it positively proved already sit at
  the catalog version. On the authoring machine's own already-current fleet this takes the sweep
  from 66 `claude plugin update` calls to **0**.

  **The selector fails open by construction, and that is the dominant path, not an edge case.** An
  id whose catalog version cannot be read is emitted as a candidate, exactly as if no pre-filter
  existed. That covers an object-valued `source`, an unmaterialized plugin directory, a manifest
  with no `version`, and unparsable JSON. Measured across the nine marketplaces registered on the authoring
  machine: the version resolves for **every** entry of five (`melodic-software` 70/70, plus four
  single-plugin marketplaces), **partially** for two (`claude-plugins-official` 13/53,
  `dotnet-agent-skills` 1/15), and for **none** of two (`anthropic-agent-skills` 0/5, `caveman`
  0/1). So a marketplace the pre-filter cannot narrow at all is an ordinary outcome, not a
  malfunction. `fleet-state.test.sh` proves the degradation as an equality: with no catalog version
  readable, `update-candidates-user` output is byte-identical to `installed-user`.

  **The manifest it reads must sit inside the marketplace checkout, and that is enforced
  physically.** A catalog entry's `source` is third-party content, and the only unsafe direction
  this pre-filter has is *withholding* an update. A foreign manifest that happens to carry the
  installed version string would suppress a real update. A lexical `../` refusal is not sufficient,
  because a symlink inside the checkout pointing outside it is reached by an ordinary `./name`
  source that no string inspection can see. So the resolved manifest path is required to sit under
  the resolved checkout root, with symlinks followed. `fleet-state.test.sh` covers both: a real
  symlink escape (created with `MSYS=winsymlinks:nativestrict` so Git Bash emits a link rather than
  silently deep-copying, and skipped where the platform yields no real symlink) is refused, while an
  in-checkout directory of the same shape still resolves.
- **`project_root`** (top level): the resolved project root, or `null`. Closes the F1 silent no-op:
  `currentProject` is a tri-state whose `null` collapses "no project context resolved at all"
  together with "this is a user-scope record", so a run from `$HOME` and a run inside a repo with
  no in-repo installs produced an identical downstream signal and an identical report.
- **`user_scope_orphans`** (top level) plus an `--ids user-scope-orphans` selector: ids holding a
  project/local record and no user-scope record. Structurally invisible before: `divergences[]`
  discards any id with fewer than two records, and `missing_from_user_install` excludes ids that
  are installed somewhere, so nothing in the output named them.
- **`projectPathPresent`** on every project/local `installed[]` record and every
  `divergences[].scopes[]` entry. Advisory only, never a filter.
- Five eval cases covering the silent-failure paths the suite never reached (skipped in-repo step,
  `sync all` marketplace coverage, absent-`projectPath` handling, pre-filter fail-open, and the
  version-capture divergence branch).

### Fixed

- **Step 2 no longer skips silently.** It now branches on `project_root` and the report carries a
  fixed `In-repo:` row in all three states, including `skipped: no project context resolved`.
- **`sync all` no longer sweeps one marketplace while reporting as though it covered every one.**
  Steps 2–5 are the per-marketplace loop body and every `--ids` call carries `--marketplace`.
- **Divergences are no longer routed to a `converge` command that cannot run.** Records whose
  `projectPath` is not present get their own report section, outside the actionable Divergences
  count, and `converge` emits them as *blocked* rather than as runnable commands.
- **`pluginConfigs` scope claim corrected.** It is read from user settings, `--settings`, and
  managed settings only, ignoring project and local entries (since v2.1.207), while
  `enabledPlugins`, read by this same skill, still honors them. The old text said "some
  `pluginConfigs` scope", which invited setting `install_new` in a repo where it does nothing.
- **`/reload-plugins --force` guidance restated as the docs' two-step.** The trigger is prompt-cache
  invalidation; the MCP-server case is the common cause, not the only one.
- **Divergence count split** into run-caused versus pre-existing, so the report stops presenting
  skew the sweep itself just created as discovered drift.
- **`sync` now reports when it updated `claude-ops` itself**, naming that the algorithm which ran is
  the pre-update one.
- **TOCTOU wording matches the implementation**: the re-read boundary is the step, a loop body is
  deliberately snapshot-driven, and the inert "outcome didn't match the snapshot" detector is
  replaced with the one signal that is actually distinguishable.
- **`install_new: all` recurrence** and **unset-`userConfig` install notices** now have report slots
  instead of living only in prose.
- **`setup`: the headless `--config` route no longer prescribes an uninstall/reinstall cycle.**
  Rerunning the install writes the option against an already-installed plugin. It prints
  `already installed` and still writes the value (verified on Claude Code 2.1.240, for a
  non-sensitive option at `user` scope; a `sensitive` option and `project`/`local` scope were not
  covered, and the wording says so). The old cycle was unnecessary and actively destructive:
  uninstalling drops the whole stored `pluginConfigs` entry, resetting all fifteen options to
  their manifest defaults (the previous text miscounted them as fourteen, and the
  `*_audit_enabled` toggles as seven rather than eight).

  It also separates the two claims a reader conflates: the **write** lands, but the **running
  session's** behavior does not change. `${user_config.*}` is injected at skill load and each
  hook's `CLAUDE_PLUGIN_OPTION_*` comes from an environment fixed at session start, so a
  same-session `check` still reports the OLD value and reading that as a failed write is wrong.
  Verify in a fresh session.

  Wording matches the fleet-wide correction landed in #3115 verbatim apart from this plugin's own
  option list, so the copies stay identical rather than drifting into a claude-ops variant. This
  closes a live contradiction on `main`: #3115 regenerated this plugin's README with the corrected
  guidance while `skills/setup/SKILL.md` still prescribed the destructive cycle, a gap that PR's
  own reviewer flagged and could not fix because the file sits in this change set's fence.

### Changed

- The `versionsMatch` filter rule now has one origin (`context/scope-semantics.md`); `SKILL.md`,
  `gotchas.md`, and `converge.md` point at it instead of restating it a fourth time.
- New gotchas: a `projectPath` outliving its directory, a spoke file never receiving
  `${user_config.*}` substitution, and `sync` updating its own plugin mid-run.
- `SKILL.md`'s "index, not a substitute" rule now names its two deliberate exceptions and why they
  must live in the hub.
- Version capture now instructs retaining the pre-sweep snapshot for the whole run. It is the sole
  source of every `<old>`.

### Deferred (audit findings deliberately not closed in this release)

- **`--run-log` written by `fleet-state.sh`** (audit remediation 19, F12's most ambitious tier).
  The script's own header advertises it as read-only, and the auditor's correction notes the
  tension. F12's cheapest tier, retaining the pre-sweep snapshot, is implemented instead. A durable
  log, if wanted, belongs in a sibling script that owns it rather than in the read-only inspector.
- **A fourth `install_new` value with declined-install memory** (remediation 20, F9's durable fix).
  Needs persistent state the skill does not have today; the recurrence clause narrates the surprise
  rather than removing it.
- **F14 (description trigger-phrase trim).** The repo's own `check-changed-skills.sh` gate enforces
  trigger-keyword preservation against `HEAD` and fails a dropped phrase as an auto-invocation
  regression. The finding is cosmetic (the skill sets `disable-model-invocation: true`, so the
  phrases only serve as `/`-menu help) and is not worth fighting a validator for.
- **A `--selfcheck` that reports whether the rendered `install_new` value is the literal placeholder
  token** (F8's most ambitious tier). F8 graded the *record*, not the claim. The defect was a stamp
  with no recheck trigger, and that is fixed. Turning the prose stamp into a runtime observation is
  a separate enhancement.
- **An upstream issue for the absent record-reaping verb** (remediation 21), not a change to this
  repository.

## [0.35.4]

### Fixed

- **Docs:** README only. The generated options block's headless route no longer implies
  `--config` applies at install time alone, and now carries the CLI version its claim was
  verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)); two upstream
  links that resolved to empty backward-compatibility anchors on the settings page were
  repointed at the headings that hold the content. Emitted by
  `scripts/sync-plugin-options-docs.py`, which regenerates every plugin README from one
  template, so this plugin's README moves with the fleet. This plugin's `setup` skill is NOT
  touched here. The same correction lands there separately.

## [0.35.3]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.35.2]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** `audit-performance`'s paused-sweep route to
  `/claude-config:audit`; `morning-brief`'s two boundary hand-offs
  (`/source-control:babysit-prs`, `/claude-ops:observability`); `observability`'s
  `/claude-ops:known-issues` boundary and its `context/read-routing.md` routing line. The
  `audit-install-state` handoff tables are deliberately untouched: they are marked
  "Handoff (not executed here)", and two of their targets (`/claude-ops:plugins`,
  `/disk-hygiene:clean`) are `disable-model-invocation: true`, which the rubric's
  invocation-reach invariant puts out of a skill's reach. Wording only.

### Fixed

- **`morning-brief`: `fetch_repo_label_names` was called 116 lines before it was defined.** The
  live-source probe that short-circuits the parked-decisions section on a fixture label inventory
  called `fetch_repo_label_names` (and `label_exists_in_repo`) while both definitions still sat
  further down the file, so at that point in execution the call died with `command not found` and
  the probe silently never short-circuited. Both definitions now sit immediately after the `jq`
  presence check, ahead of their first caller, with a comment saying why the order
  matters. This is a pre-existing bug, reproducing unchanged at `origin/main`, surfaced
  by the new eval suite's sibling test run: `morning-brief.test.sh` went from 2 failing cases
  (`[41] missing decision label degrades gracefully`, `[43] empty label inventory degrades
  decision section`) to all 83 passing.
- **`audit-performance`: the `(settings fix)` gloss re-attached to the skill it describes.**
  "route a paused sweep to `/claude-config:audit`, invoked via the Skill tool (settings fix)" read
  as though the Skill tool were the settings fix; the gloss now follows the skill name.

### Added

- **`morning-brief`: its first eval suite (#3002).** Seven cases pinning the shipped contract:
  run-the-script-and-print-verbatim, the read-only refusal, repo resolved from `gh repo view`
  rather than hardcoded, per-section degradation when no telemetry issue or queue labels exist,
  merge-readiness authority routing to `/source-control:babysit-prs`, local telemetry routing to
  `/claude-ops:observability`, and the post-merge timestamp discriminator behind Stranded
  findings. Required because the changed-skill gate demands evals for any touched SKILL.md, and
  this was the one swept skill in the plugin without a suite.

## [0.35.1]

### Fixed

- **`audit-install-state`: the emitted CSV no longer lets a scanned path execute as a spreadsheet
  formula.** `write_csv` passed `relpath`, `surface`, `number_meaning`, `liveness`,
  `liveness_reason`, and `evidence` straight through `csv.writer`, and every one of those is derived
  from walking the install tree. A plugin, project, or worktree directory under `~/.claude` may be
  named anything, including `=HYPERLINK("http://x","click")`, and a spreadsheet evaluates a cell
  opening with `=`, `+`, `-`, or `@` as a formula. The skill's whole reason for emitting this file
  is that it is the artifact where "every file" literally exists and is read row by row, so it lands
  in a spreadsheet by design. A new `csv_safe` prefixes such a cell with a single quote, which
  spreadsheets read as "the rest is literal text" while `grep`, `csv.reader`, and the eye still see
  the original; leading tab, CR, and LF are covered too, because a spreadsheet strips them before
  deciding, so `\t=cmd()` evaluates exactly as `=cmd()` does. Integer and boolean cells pass through
  untouched.

  Found while porting an upstream skill whose logging helper carries this guard
  (`docs/upstream/cursor-pstack.md`, the `show-me-your-work` section); looking for somewhere in the
  fleet to apply it turned up a live exposure rather than a hypothetical one. Covered by
  `TestCsvFormulaInjection`, which was confirmed discriminating: with the guard disabled in memory
  its cases fail, and pass with it restored.

## [0.35.0]

### Added

- **`audit-skill-visibility` gains a pair co-occurrence reading (closes #3048).**
  `scripts/skill-pair-cooccurrence.sh` answers a question the visibility audit does not: not *can*
  the model see a skill, but does one skill's run actually coincide with another's, the case being
  "skill X's instructions tell the model to invoke skill Y; does that happen?"

  **Placement is a correction to the filing.** The item proposed `observability` as the natural
  home; that plugin's own `context/read-routing.md` already assigns *interpretation* of skill-usage
  data to `audit-skill-visibility` and keeps only the store, the pipeline, and retention. The
  routing table was right and the guess was wrong.

  **It is a proxy and refuses to be read as more.** The `SkillUse` record carries no caller
  attribution. A PostToolUse hook on the Skill tool receives `tool_name`, `tool_input`, and
  `tool_response`, and nothing in that payload names the skill whose instructions caused the call.
  So the script observes only that both skills fired in the same `(project_id, branch)` group,
  ordered by timestamp; a callee the user typed by hand counts identically to one the caller
  produced. There is no session id either, so that group key merges two sessions on one branch and
  splits one session across a branch switch. The caveat is printed in **both** renderers, prose
  and `--json`, because a machine consumer stripping it is the same defect as a human not seeing
  it.

  It inherits this skill's refusal rather than routing around it: below the 30-day exposure floor
  (the same constant `audit_skill_visibility.py` uses) or below a minimum denominator, it returns
  `WITHHELD` with a reason instead of a small number. **The trap it exists to refuse is the empty
  denominator.** If the caller never ran, "0% of its sessions also used the callee" is a claim
  about a population that was never observed, not a rate of zero.

  33 regression cases. The guards were checked by removing them and confirming the relevant cases
  fail: dropping the empty-denominator branch and neutering the span-floor comparison each turn
  green red. One case caught a real defect in the first draft: the header promised malformed rows
  cost only themselves while `jq -s` failed the whole file on the first bad line; the read is now
  `jq -Rn` with `fromjson?`.

## [0.34.0]

### Added

- **`audit-skill-visibility --installed` audits the fleet that is actually installed**, resolved
  from `~/.claude/plugins/installed_plugins.json` rather than from a directory that happens to sit
  under the current working directory. `--plugins-root` measures a checkout; `--installed` measures
  the install. Measured here the two differ and both are right: the repo held 221 skills, the
  installed fleet 216. Three plugins present in the checkout were never installed.

  **The manifest lists one entry per install SCOPE, not per plugin**, and that distinction
  changes the count rather than being cosmetic. On this machine 67 plugins carried 134 entries: a `project`
  and a `user` install of the same marketplace, bound to the same `projectPath`. Because the fleet
  is the denominator the listing budget is measured against, counting entries would have roughly
  doubled the reported overflow and fabricated the headline number. Resolution keys by plugin
  identity, and the report prints both counts so the collapse is auditable instead of trusted.

  **Multi-scope installs resolve by the documented precedence `local > project > user`**: the
  record that loads is the highest-precedence *applicable* one, never the newest version installed.
  The rule, including its explicit warning against the newest-version heuristic, lives in this same
  plugin's `skills/plugins/context/scope-semantics.md`. Getting it wrong is not cosmetic: 7 plugins
  here ship different skill *sets* between scopes and 19 skills different `description` text.
  Superseded records are listed under a new **Fleet resolution** section so a pin being outranked is
  visible rather than silently ignored.

  **Records that cannot load here are excluded and reported.** `project` and `local` installs carry
  the `projectPath` they belong to and load only in that project; counting another project's records
  would inflate the fleet with skills the model can never see. The current project is taken from
  `CLAUDE_PROJECT_DIR`, falling back to the working directory.

  **A directory-source marketplace loads its checkout**, not either cached `installPath`, verified
  by a skill executing out of the marketplace directory. The plugin root for those comes from the
  catalog's declared `source`, because `plugins/<name>` is the common layout but not a rule: an entry
  may declare `.` or any other directory, and assuming the layout would silently drop its skills.

## [0.33.2]

### Fixed

- **`audit-skill-visibility`'s own docs now describe the skill that shipped.** Three strings were
  left behind by the two late changes in 0.33.0: the `audit-skill-starvation` → `-visibility`
  rename, and the commit that added the live collection path. The *Run it* section and
  `argument-hint` documented only `--fixture`, so an operator following the documentation
  hand-authored a JSON bundle instead of running the engine live, the path that actually answers
  the question the skill exists for. The live invocation is now the primary form, with `--fixture`
  described as the reproduction path the tests use. *Run it* also now states where each live input
  comes from, because the two resolve differently and the difference matters: usage reads
  this machine's `~/.claude.json` wherever you run it, but the fleet being audited defaults to
  `./plugins` **relative to the current directory**, so outside a plugins-layout checkout the bare
  command exits non-zero with `no skills found` and `--plugins-root <dir>` is required. Nothing is
  silently audited either way. The field
  table's `starvation` row said "Phase 3" for a field that has computed live since the skill
  shipped, and the Markdown report's H1 still read "Skill starvation report". No behavior change:
  the engine, its collection paths, and its verdicts are untouched.

## [0.33.1]

### Changed

- **`claude-ops-paths.test.sh`'s Windows path fixtures now carry `portability-ok:` markers**, so the
  whole-repo `check-shell-portability.sh --all` audit runs clean instead of reporting three hits it
  will always report. The backslashes in `'C:\temp\skills'`, `'\\server\share\skills'` and
  `'telemetry\skills'` are the input these cases normalize, not GNU `\s` classes, so the construct
  cannot be spelled away. An exemption with a stated reason is the correct disposition. Each marker
  rides its own `case` arm rather than a shared comment block above them, so reordering the arms
  cannot silently detach an exemption from the site it excuses. No behavior change; the suite's
  assertions are untouched.

## [0.33.0]

### Added

- **`/claude-ops:audit-skill-visibility`: audit whether the model can actually SEE each installed
  skill.** That is the question behind "why does most of my fleet never get used?": a skill the model
  cannot see can never be chosen, so unused is very often a visibility failure rather than a
  preference. *Visibility* is Claude Code's own term here, since `skillOverrides` is documented
  under "Override skill visibility", and this skill audits every way a skill loses it.
  Claude Code budgets the model-visible skill listing at `skillListingBudgetFraction` of the
  context window and, when it overflows, drops descriptions starting with the skills you invoke
  least. A skill at zero usage therefore loses its description, loses the keywords a request would
  match against, and stays at zero. So "unused" is partly self-causing. The skill separates **starved**
  from **genuinely unwanted** from **not observable**, across three independent fields
  (`reachability`, `observation`, `starvation`) rather than one flat verdict, because those demand
  opposite actions: only `model-reachable` with no observation is a starvation candidate, `user-only`
  means you type it by design, and `misconfigured` is a fix that must never read as a removal.

  Two properties are enforced rather than documented:
  - **Cold verdicts are withheld when the data cannot support them.** A store younger than the window
    being asked about cannot distinguish "never invoked" from "never observed"; reporting the second
    as the first libels most of a fleet on any fresh install. Every window is clamped to a computed
    `observed_horizon`, and declined claims appear in a first-class `withheld` section with reasons.
  - **Sources are reconciled, never summed.** Native counters and `skill-usage.jsonl` record the same
    invocation, so at a given instant the count is the max across sources, while two same-instant
    events from ONE source still count twice, because those are two real invocations.

  The listing-overflow figure is computed from documented settings alone (budget = fraction ×
  context window × bytes-per-token, against summed description lengths), so it needs no undocumented
  constant; which particular skills lose descriptions is a labeled likelihood band. Skills with
  `disable-model-invocation`, bundled prompt skills, and `name-only` overrides spend no description
  budget and are excluded from both the sum and the ranking.

### Changed

- **`clean` can prune `skill-usage.jsonl`, opt-in and on its own window.** Inert unless
  `--skill-usage-scope` is passed, so a run without the flag behaves exactly as before. That is the
  rollback path. Its window is `--keep-skill-usage-days` (default 365, far longer than the 30-day
  hook-events window) because a starvation report wants long history and those rows carry skill
  names and branches only. Scope and directory arrive as **flags, never environment**: a
  skill-spawned `clean.sh` inherits no `CLAUDE_PLUGIN_OPTION_*`, and `CLAUDE_PLUGIN_DATA` in that
  context was observed pointing at an unrelated plugin's data directory, so `data-dir` demands an
  explicit `--skill-usage-dir` and traversal is refused outright.
- **`lib/state-key.sh` added as a registered carrier** and enrolled in `scripts/sync-state-key.sh`,
  so report paths carry a repo-identity and worktree discriminator instead of collapsing to one file
  per machine.

## [0.32.9]

### Fixed

- **Human-relay user-invoked-only skill handoffs (#2940).** `inventory`,
  `audit-performance`, and `audit-install-state` no longer instruct the agent to
  route/hand off to `/claude-ops:plugins audit` or `/disk-hygiene:clean`
  (`disable-model-invocation: true`); they tell the user to run those skills.
  Question|Owner tables and "Deletion belongs to …" ownership prose unchanged.

## [0.32.8]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.32.7]

### Fixed

- **Test harness no longer lets a fixture's git identity land in the caller's
  repository ([#2840](https://github.com/melodic-software/claude-code-plugins/issues/2840)).**
  `claude-ops-test-helpers.sh` now clears `GIT_DIR`, `GIT_WORK_TREE`,
  `GIT_INDEX_FILE`, `GIT_COMMON_DIR`, `GIT_PREFIX`, `GIT_OBJECT_DIRECTORY` and
  `GIT_CONFIG` at source time. `git -C <fixture>` is a readability guard, not an isolation
  guarantee: an exported **absolute** `GIT_DIR` overrides repository discovery,
  so `git config`'s default `--local` scope resolves to the caller's gitdir and
  the fixture identity is written there instead, leaving the fixture with no
  `.git` and silently re-authoring the caller's next commit. `GIT_CONFIG` is
  cleared as a **second** leak path rather than another spelling of the first:
  it replaces the file the `git config` subcommand reads and writes, so an
  identity write follows it past `-C`, past a cleared `GIT_DIR`, and past the
  working directory. Test-only change; no shipped hook behavior is affected.

## [0.32.6]

### Fixed

- **Hook-failure audit classifies a record three ways, and says so when it cannot tell (#2849).**
  0.32.5 (below, unreleased) split the message two ways and treated `exitCode` 126 or 127 as
  launch-failure evidence on its own. Review found that predicate wrong: a registered shell hook
  launches successfully and still exits 126 or 127 whenever a command *inside* it is missing or not
  executable, so labeling that a launch failure hands the operator the restart-the-session remedy
  for a defect restarting cannot touch. That is the exact misdiagnosis #2849 exists to fix, in a narrower
  shape. Classification is now three-way:
  - `launch failure`: the record's stderr carries an exec-failure signature (`execvpe`,
    `execve(`, `exec format error`). **Signature evidence decides this regardless of exit code.**
  - `completed non-zero exit`: no signature, and `exitCode` is not 126 or 127.
  - `ambiguous: exit 126/127 with no exec-failure signature`: the message states plainly that both
    readings are possible and gives **both** remedies (check that the registered command exists and
    is executable, *and* read the hook's own logic for a command it could not run) rather than
    picking one.

  The measured corpus (175 records, 2026-08-16) is why neither signal alone is sufficient: 163
  records carry an `execvpe` signature at `exitCode` **1**, and the single `exitCode` 127 record
  carries **no** stderr signature at all. Exit code and signature are close to independent in
  practice. The signature set still deliberately excludes `command not found`, `cannot execute`,
  and cmd.exe's `is not recognized as an internal or external command`: a successfully launched
  hook prints all three about a command it ran itself.

  **Disclosed deviation from the issue.** Acceptance criterion 2 of #2849 said `exitCode` 126/127
  **or** an exec-failure stderr signature keeps the launch-failure wording. That `or` is too loose
  for the reason above, so this change deliberately refines the criterion it closes: 126/127 with
  no signature is reported as ambiguous instead of as a launch failure. Nothing else in the
  criteria changed, and the launch-failure wording is still kept verbatim wherever signature
  evidence supports it.

## [0.32.5]

### Fixed

- **Hook-failure audit tells a launch failure apart from a completed non-zero exit (#2849).** The
  `hook-failure-audit` Stop hook emitted one unconditional sentence, "A hook that fails to launch
  enforces nothing", plus a restart-the-session remedy, on every record, including a hook that ran
  to completion and exited non-zero, the exact case #2593 was written for. Each record is now
  classified, and the diagnosis and remedy follow the classification: the launch-failure wording
  and the restart remedy are kept verbatim where they are correct and are simply not asserted about
  a hook that ran. Classes are counted per record, so one registration that failed several ways in
  the same unwarned batch is labeled with each class's own count and gets each class's sentence,
  rather than being relabelled by whichever record happened to come last; the per-class message
  flags are computed from those per-record counts, never from the collapsed group value. The class
  names and the discriminator that assigns them were refined under 0.32.6 above before either
  version shipped. `exitCode` alone cannot carry the split: all 175 records in the measured corpus
  (2026-08-16) have a non-null `exitCode`, and 1 is the code the WSL relay reports for its own exec
  failures. The completed-exit wording asserts only the absence of exec-failure evidence, never a
  positive launch, so a record with no `exitCode` at all is not told it launched.
- **The harness's synthesized "no stderr" sentence is no longer attributed to the hook (#2849).**
  The empty-stderr placeholder shipped in 0.32.2 keyed on `.stderr == ""`, a shape Claude Code does
  not emit: 0 of 175 measured records carry it, while 12 carry the literal
  `Failed with non-blocking status code: No stderr output`, which passed through verbatim and read
  as though the hook had emitted that sentence. Both shapes now render as
  `last stderr: (none — hook produced no stderr)`. A real stderr is still passed through unchanged;
  the match is exact, not a prefix.
- **Maintainer-facing prose removed from the operator-facing message (#2849).** The sentence
  "Includes exitCode and an empty-stderr placeholder so silent Stop failures remain attributable
  (hookName + command)" explained the fix's implementation to an operator trying to act on an
  incident, and is gone.

## [0.32.4]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.32.3]

### Changed

- **`known-issues/context/registry-schema.md` is now a pointer, not a copy.** A repo-wide
  derivability audit (#2695) spot-tested the doc: a fresh-context agent reproduced every field,
  enum, and validation rule from `scripts/registry_manager.py` alone, and more accurately than the
  restatement. The file now points at the script's `REQUIRED_FIELDS` / `VALID_CATEGORIES` /
  `VALID_STATUSES` / `validate_issue()` / `resolve_data_dir()` instead of restating them.

## [0.32.2]

### Fixed

- **Hook-failure audit names exit code and empty stderr (#2593).** Stop-hook
  failures that produce the harness line "No stderr output" still leave a
  `hook_non_blocking_error` transcript attachment; the audit message now
  includes `exitCode` and an explicit `(no stderr output)` placeholder, and
  points operators at `hook_failure_audit_enabled` (default true).

## [0.32.1]

### Added

- **`plugins`:** `fleet-state.sh --ids <selector>` emits the id list each `sync` step loops: one
  record per line, tab-separated, first field always the fully-qualified `<name>@<marketplace>`,
  CR-free by construction, so no caller hand-writes `jq -r … | while read` over the JSON.
  Selectors: `installed-user`, `current-project`, `missing-user-install`, `missing-enabled`.
  `current-project` carries the record's `scope` as a second field, because one plugin can hold both
  a project- and a local-scope record for the same repo and the id alone cannot pick the right `-s`
  flag. Refuses an unknown or absent selector (validated at parse time, so it reports as a usage
  error even when the marketplace is also unresolvable) and `--all` (no single block to project),
  rather than emitting a silently-empty list. A per-marketplace failure block goes to stderr in this
  mode, never stdout, since a `< <(…)` consumer cannot see the exit status and would read the error
  JSON as an id (#2578).

### Fixed

- **`plugins` sync steps taught an unguarded `jq` loop.** Steps 2-5 said "take `fleet-state.sh`'s
  `installed[]` / `missing_*`" and loop, without supplying the extraction, so every reader wrote
  their own `jq -r`. On Windows the native `jq` writes stdout in text mode and `$(…)` strips only
  the trailing CRLF, so every id but the last reached `claude plugin update` as
  `<name>@<marketplace>\r` and failed with `Plugin "<name>" not found`, text identical to the
  bare-name gotcha, so it misread as that. Observed live: 64/65 updates failed. Steps 2-5 now cite
  `--ids` (#2578).

### Changed

- **`plugins` gotchas: corrected the CRLF mechanism.** The CR section claimed a single-line capture
  retains the `\r`, which predicts the wrong symptom (all ids failing). Verified on jq 1.8.2 / MSYS
  bash 5.3.9: `$(…)` strips the trailing `\r\n` as a unit, so a single-line capture is clean and
  only multi-line output keeps a CR on every line **but the last**, the all-but-last signature that
  identifies the cause on sight. Also records that `mapfile -t` has no last-element reprieve, and
  that jq→jq relays are self-cleaning because jq's stdin is text-mode too, which narrows the hazard
  to jq output reaching a non-jq consumer (#2578).

## [0.32.0]

### Added

- **`hook-failure-audit` (Stop): surface hook launch/exec failures Claude Code records
  only as `hook_non_blocking_error` transcript attachments and shows to nobody (#2577).**
  A hook that fails to launch is a non-blocking error: the guarded tool call proceeds
  as if approved, silently. The #1416 incident class proved an in-plugin detector is no
  shelter: disk-hygiene's own Stop monitor shared its guard's registration form and died
  the same launch death on all 23 of its runs (163 unsurfaced failures total on the
  incident host, 22 of them AFTER the fix was on disk, in a session still running the
  stale pre-fix config). This detector is decoupled: it lives here, launches through
  this plugin's always-shell-form registrations, tails a bounded transcript window, and
  matches structurally (`.type == "attachment"` and
  `.attachment.type == "hook_non_blocking_error"`, never substring, so a
  `hook_success` quoting an error text or a message quoting a failure record cannot
  fire it). Warns via `systemMessage` once per session per distinct failing hook
  registration, whose identity is `(hookName, command)`, since several plugins register on
  the same event+matcher (re-warns when a NEW registration starts failing; marker loss
  degrades toward re-warning, never silence), names the stale-session restart remedy,
  and emits the standard telemetry envelope with privacy-safe subjects (hook names
  only). Kill switch: `hook_failure_audit_enabled`.

## [0.31.14]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.31.13]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.31.12]

### Fixed

- **`morning-brief` Queues section no longer hardcodes melodic-software queue labels
  on live runs (#610).** Default labels remain the melodic-software taxonomy, but
  live queries now filter to labels that exist in the target repo (like the
  telemetry-issue path, degrading to "no queue labels found" when none match).
  Pass `--queue-labels` to pin a custom comma-separated set and `--decision-label`
  to pin the parked-decision label.

## [0.31.11]

### Fixed

- **`skills/plugins` `sync` wrote a committed settings file, breaking the skill's own invariant.**
  SKILL.md states that `converge` is the one action that may touch a committed
  `.claude/settings.json`, and only behind a per-plugin confirm. Step 5 issued
  `claude plugin enable <id> -s project` for any `currentProject: true` completeness gap, and that
  call writes exactly that file (verified on Claude Code 2.1.228 in 0.31.8). 0.31.8 documented the
  exposure and asked the report to name it; this removes it. Step 5 now enables automatically only
  at `user` and `local` scope, since neither is team-shared state: `local` writes the gitignored
  `.claude/settings.local.json`. Step 5 reports a `project`-scope gap as an "Action needed" row
  carrying the runnable `cd`-into-its-own-`projectPath` command instead of filling it. Confirming
  was rejected as the fix: `converge` can afford a confirm because it aborts in an autonomous
  session, while `sync` is the headless maintenance action with no such abort, so there may be no
  human to answer. No `sync` path writes a committed settings file after this change.

## [0.31.10]

### Fixed

- **`plugins` SKILL.md: `install_new` userConfig prose no longer embeds a live placeholder in its own
  unset-state explanation (#2522).** Explanatory sentences now describe the placeholder token by
  shape (`${user_config.…}`) or by reference to the **Configured value** line; only that line keeps
  the live `${user_config.install_new}` substitution site Step 4 branches on.

## [0.31.9]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.31.8]

### Fixed

- **`scope-semantics.md` claimed `converge` was the only action that surfaces a settings diff.**
  False by its own new evidence: `sync`'s Step 5 issues `enable <id> -s <that scope>`, and
  `enable -s project` writes the committed file the same way `install` does. The update exemption is
  re-verified and still holds, but it is now documented as the exception rather than the rule.

### Added

- **`scope-semantics.md` gains a verified write-behavior table for project scope.** `install`,
  `uninstall`, `enable`, and `disable` at `-s project` all write the committed
  `.claude/settings.json`; `update` does not; `-s local` writes the gitignored
  `.claude/settings.local.json` instead. Also recorded: `enable -s project` gates on the *merged
  effective* value, so enabling an id that is `true` only at user scope fails rather than writing a
  project entry.
- **`sync.md` Step 5 names its own exposure.** A `-s project` enable can leave a team-shared tracked
  file modified with no diff surfaced, the failure class `converge` Step 5 prevents, in the default
  action. Flagged with instructions to name it in the report; the diff-surfacing remediation is
  tracked separately.
- **`gotchas.md` records that a subdirectory install is invisible to the skill.** The CLI keys
  `projectPath` on the literal cwd, so installing from `<checkout>/nested/subdir` recorded that
  subdirectory and created its own `.claude/settings.json`, while `fleet-state.sh` resolves the
  checkout root. A plugin installed below the checkout root therefore never matches
  `currentProject`, never updates, and never appears in a divergence row, while still loading in
  that subtree. The same mechanism is why two `git worktree` checkouts of one repo pin
  independently, which `converge` Step 2 now states directly.

## [0.31.7]

### Fixed

- **`skills/plugins` predicted the wrong settings-write behavior for `converge`.** `converge.md`
  Step 5 said `uninstall -s project` "can remove an `enabledPlugins` entry" from committed settings,
  which reads as "a clean tree means nothing was written". It always writes: verified on Claude Code
  2.1.228 with single calls against a clean tracked `.claude/settings.json`, it empties the map to
  `"enabledPlugins": {}` rather than deleting the key, writes the key even into a file that never had
  one, and rewrites the file in Claude Code's key order so unrelated sibling keys move. Step 5 now
  checks every touched project unconditionally and classifies the diff as inert (empty map plus
  reorder: recommend discarding, so a team-shared file carries no churn) or substantive (an entry
  actually removed: the user decides). `scope-semantics.md` records install's and uninstall's
  behavior as a section beside the update exemption, which was re-verified on the same version and
  still holds.

### Added

- **`skills/plugins` records that project scope keys on the working directory, not the repository.**
  Verified by uninstalling one id in a repo's main checkout and watching its `git worktree`'s record
  for the same id survive. Two checkouts of one repo share a `.git` and a tracked
  `.claude/settings.json` yet pin independently, so `converge` must keep them as separate rows with
  separate `cd` targets. Converging one never clears the other.
- **`sync.md` records one observation on `installed_plugins.json` write timing.** A 63-plugin
  user-scope sweep on 2.1.228 had all 21 CLI-reported updates already visible to a post-sweep
  re-read. Logged as a single data point that does not retire the `<new>` fallback, since it shows
  only that the write landed before the re-read on that run.

## [0.31.6]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.31.5]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.31.4]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.31.3]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.31.2]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.31.1]

### Fixed

- **`skills/inventory` bundled-skill fields could bleed from the next registration.** The extractor
  read each registration through a fixed 4000-character window, the failure mode `build_brace_map`
  exists to prevent for commands, and the one `reference/extraction.md` names as the thing not to
  do. A registration omitting a description adopted the following one's. Fields are now bound to
  their own literal via the brace map, and an unmatched brace is counted and surfaced rather than
  silently skipped.
- **Manifest-declared component paths were ignored.** `PLUGIN_COMPONENTS` carried a manifest key per
  component and a comment claiming the manifest is read before the tree; nothing read it. A declared
  path replaces the default directory, so scanning defaults regardless reported components a plugin
  does not ship. Dotted keys resolve the `experimental` block.
- **`--self-check` lost its diagnostic when no binary was found.** `pick_binary` stores its
  explanation under `reason`; the self-check path read only `error` and printed a generic message.
- **An unreadable CLI version passed silently.** It is itself a drift signal, so it now degrades the
  verdict instead of skipping the comparison.
- **`--self-check` degraded and an argparse usage error both exited 2.** A CI gate treating 2 as
  "degraded, warn" would silently swallow a mistyped flag. Degraded is now 3, leaving 2 to argparse:
  0 ok, 1 broken, 2 usage error, 3 degraded.

### Added

- **`skills/inventory` reads installed plugins and project scope.** Only marketplace catalogs were
  scanned, so a plugin installed from a marketplace that is no longer cached was invisible;
  `disk.installed_plugins` now walks the plugin cache, and catalog, installed, and enabled are
  reported as three distinct sets. A project's `.claude` tree contributes skills, agents, and wired
  hook events that no machine-scope scan sees. `--project-dir` defaults to the working directory.
  Wired hook events are reported, never hook scripts on disk, which would repeat the
  present-versus-active error the skill warns about.

## [0.31.0]

### Added

- **`audit-performance`: a read-only slowness-diagnostic capture, run at the moment the machine or
  a session feels slow, before anyone restarts or deletes anything.** The failure mode it replaces
  is the folk remedy: "it was slow, so I nuked `~/.claude` and reinstalled" destroys the evidence
  and permanently confounds the fix, because a reinstall also crosses version upgrades (v2.1.216
  fixed a quadratic long-session slowdown; v2.1.208 cut per-tool-call MCP overhead up to 7x;
  v2.1.207 fixed keystroke lag, all within weeks of each other). One engine pass
  (`audit_performance.py`, Python 3.11+ stdlib only) captures the evidence to separate the three
  documented suspects: **accumulated install-tree state** (retention-sweep health including the
  silent unparsable-settings pause, plus a timed stat-walk of the whole tree whose duration
  approximates what the product's own daily sweep costs on that volume right now), **version
  regression** (CLI version, probed with its own latency recorded, since a ten-second `--version` is
  itself a finding), and **component bloat** (plugin-fleet and process censuses, with the verdict
  routed to `/claude-ops:plugins audit`). Phase timings are first-class evidence throughout: on a
  struggling machine the audit itself runs slow, and that is signal, not failure.

- **A bundled known-performance-issues reference** (`reference/known-performance-issues.md`,
  compiled 2026-08-12 under the upstream-drift stamp discipline) carrying the 2.1.2xx performance
  fixes with dates, the source-level accumulated-state mechanisms confirmed against v2.1.228 (the
  daily whole-tree sweep walk; the unparsable-`settings.json` silent sweep pause; `history.jsonl`
  and home-root `~/.claude.json` as the two never-swept growth files; uncapped resumed-transcript
  render cost), the weak evidence base behind the nuke-the-directory remedy, and the
  Windows-specific amplifiers (Defender per-file taxation, hidden non-elevated exclusion reads,
  Desktop-vs-CLI surface discipline). `/claude-ops:known-issues` remains the live-search
  complement.

- **Hard read boundaries.** The engine mutates nothing anywhere, never elevates (Defender guidance
  is advisory text for the operator's own elevated shell), and its content-read allowlist is two
  files: `settings.json` and `.last-cleanup`; `~/.claude.json` values and `history.jsonl`
  contents are stat-only line items, never opened. The skill reports and routes: deletion belongs
  to `/disk-hygiene:clean`, per-project shedding to `claude project purge`, deep inventory to
  `/claude-ops:audit-install-state`, and settings repair to `/claude-config:audit`.

## [0.30.0]

### Added

- **`skills/inventory`: read-only enumeration of the complete invocable surface.**
  Answers "what can this machine actually invoke, and where did each thing come from" in one
  report: built-in CLI commands with aliases and hidden/gated markers, bundled skills, and every
  component of every installed plugin across all marketplaces. Built-in and bundled surfaces are
  read from the shipped binary because upstream publishes no built-in command list.
  `docs/en/slash-commands` and `docs/en/skills` return byte-identical markdown since commands were
  merged into skills, so no documentation source is complete for them. Filters accept either a
  flag (`--builtin`, `--plugins`, `--marketplace <name>`, `--agents`, `--hooks`, `--diff`) or the
  equivalent sentence; one extraction feeds every view.

  The extraction survives ordinary releases by resolving at runtime what changes between them:
  registrar names come from the bundle's export maps (`registerBundledSkill:()=>xu`) rather than a
  hardcoded minified identifier, the bundle is located by export-name anchor rather than section
  layout, and each command's fields are read by brace depth rather than a text window. Adjacent
  minified literals otherwise bleed into one another. `scripts/inventory.py` needs only Python
  3.11+; no `strings`, `jq`, or PowerShell, so it behaves the same on all three platforms.

  Every run carries an integrity verdict (`ok` / `degraded` / `broken`) because the failure that
  matters is not a crash but a clean-looking short list. Canary commands, a minimum resolved-to-
  registration-token ratio, a sweep for unrecognized registrar-shaped exports, and the
  resolved-versus-seen gap on bundled skills each convert a quiet shortfall into a stated one; a
  `degraded` run reports counts as floors rather than totals. `--self-check` prints one verdict
  line and exits 0/1/2 for use as a CI gate or scheduled drift check, with `/claude-ops:changelog`
  as the natural trigger. `VALIDATED_AGAINST` records the last human-verified build, so a consumer
  running an older plugin against a newer CLI is told its counts are believed rather than verified
  instead of being handed a wrong answer.

## [0.29.3]

### Fixed

- **`morning-brief --help` now lists `--stranded-days`.** The flag was parsed and documented in
  `SKILL.md` but missing from the script header that `--help` prints, so operators following
  #1938's `--stranded-days 6` instruction could not confirm it from `--help`. (#1969)

## [0.29.2]

### Changed

- **`skills/lanes/scripts` `--paginate` reads now carry `per_page=100`.**
  `restart-consumer.sh`'s telemetry-comment read and `telemetry-upsert.sh`'s comment listing
  paginated without a page size: complete, but non-conformant with the published pagination rule
  and 3.3x the requests at the 30-item default. No behavior change: both folds are page-shape
  agnostic. `telemetry-upsert.test.sh`'s `gh` stub matched the list endpoint with an exact `*/comments`
  suffix, which the query string would have fallen through silently; it now matches the query form
  explicitly.

### Fixed

- **`telemetry-upsert.sh`'s slurp rationale no longer misdescribes `gh --paginate`.** The comment
  above the comment listing claimed `--paginate` "concatenates one JSON array per page". It does
  not: with no `--jq`, `gh` merges array-shaped pages into ONE array, so `jq -s 'add'` unwraps a
  one-element slurp rather than concatenating. `--paginate` is still required (it is what makes
  a page-2 comment visible at all) and `add` is still correct, but for a different reason than the
  comment gave, and a reader trusting it would mispredict the next endpoint's shape. Same correction
  applied to the pagination fixture's header comment in `telemetry-upsert.test.sh`. Measured against
  `gh` 2.95.0.

## [0.29.1]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN, with one
  visible skip notice per session and then exit 0, which is the correct posture for every hook in this plugin,
  so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

### Fixed

- **`lane-launcher` preflight validation jq queries now fail closed on query errors.** The duplicate-name,
  path-safety, and field-typing checks in `resolve_config` ran their jq filters in command
  substitutions and treated empty output as "no problem" without checking whether jq succeeded. A
  malformed config that slipped past the sibling type gate could make a query error vacuously pass.
  Each substitution now checks jq's exit status and rejects the config when the validation query
  itself fails.

## [0.29.0]

### Added

- **`audit-install-state`: a read-only audit of the machine-scope Claude Code installation
  directory**, the `~/.claude` tree plus the home-root `~/.claude.json`, filling a gap nothing in
  the marketplace covered. `claude-config` audits a *repo's* configuration files and its coordinator
  refuses any target that is not the active project root; `disk-hygiene:clean` deliberately routes
  product-managed state *out* of its engine; `claude-ops:plugins` reads
  `~/.claude/plugins/installed_plugins.json` but nothing else in the tree. This is the missing
  sibling to `plugins` (fleet state) and `observability` (telemetry state).

  The skill is report-only and never writes to the target tree. It answers four questions and
  refuses a fifth: what is here (inventory split automatically into a per-file authored surface and
  rolled-up bulk trees, with a CSV artifact so "every file" literally exists), what Claude Code's own
  retention sweep already manages, what each number in a filename actually *is*, and whether the tree
  is in a deliberate or mid-experiment state. It does not answer "so what should I delete":
  deletion routes to `/disk-hygiene:clean`, shedding project state routes to `claude project purge`.

- **The liveness gate is code, not advice: a number in a filename is not reliably a PID.** A prior
  audit came one step from deleting `ide/22580.lock` because a process lookup for "22580" returned
  nothing: 22580 is a listening TCP port, and the real PID in the file body was alive and serving a
  running IDE integration. A lookup against a non-PID returns a clean, confident, *wrong* "dead."
  `verdict_for()` therefore classifies the naming scheme first and calls the probe only when the
  number is a PID; a spy-probe test asserts it is never invoked for `ide/<n>.lock` (TCP port),
  `rate-limits/*.tmp.<n>` (MSYS2 `$$`), `shell-snapshots/…` (epoch ms), `paste-cache/<hex>`
  (content hash), or any unrecognized numeric name. Unknown schemes fail closed, and a probe that
  cannot run reports `unverified`, never `dead`.

- **Evidence tags and sampled ranges are schema properties, not conventions.** Every emitted claim
  carries `measured` / `documented-default` / `inferred` / `no-upstream-row`, and every count that
  can move during a scan is emitted as `{min, max, n}`. There is no field a single averaged number
  could go in. A known-churning directory returning identical counts across fewer than three samples
  is flagged `unanimous_small_n_on_volatile_path`, because agreement within one moment on a dynamic
  system is a red flag rather than a confirmation.

- **Deliberate-state detection runs before any staleness verdict.** A revert ledger (`RESTORE.md`,
  `PLAYBOOK.md`, `restore*.py`, or a shallow `manifest.json` / baseline under `plugins/data/`)
  deny-lists its whole subtree. Such a directory is frequently the *only* copy of somebody's revert
  path, and a prior audit's largest near-miss was a correct check run against a tree whose state was
  deliberate. The skill also records that a ledger's own summary is not authoritative and must be
  diffed against the stored baseline.

- **The CSV artifact is complete by construction.** `--csv` writes one row per file in the scan set,
  86,653 rows for an 86,653-file install, and is the only artifact carrying per-file rows at
  all; `--authored-threshold` governs only which entries the JSON summary *labels* `per-file`
  rather than `rolled-up`. Driving the artifact off the JSON rollup instead produced
  a 169-row CSV for the same install (86,984 files at that instant; the tree is live and the total
  moved between runs) while the surrounding prose claimed completeness, so a test now
  pins `csv.rows == totals.files` and asserts a threshold of `0` does not shrink it. Omitting
  `--csv` reports `path: null` with a note that the run must not be described as covering every
  file.

- **Retention is resolved before any staleness claim, and an unparsable settings file is an
  error.** Upstream pauses the retention cleanup sweep entirely while `settings.json` fails to parse
  (unless managed settings supply `cleanupPeriodDays`), so a JSON syntax error is a retention outage,
  not a lint nit. The engine reports the effective window with its evidence tag, the sweep's own
  `.last-cleanup` watermark, and the plugin in-use sweep marker.

  The exception is measured rather than assumed: the paused-sweep finding is raised while reading
  `settings.json`, before managed settings have been looked at, so on an enterprise machine that
  supplies a valid `cleanupPeriodDays` it was left standing and told the reader that nothing is
  being swept and every staleness reading is suspect, even though the exception named in its own claim
  applied. It is now withdrawn once managed settings are measured to supply a usable value; the
  parse failure itself stays on the record in `user_settings_parse`.

  `cleanupPeriodDays` is also validated rather than merely type-checked. `bool` is an `int` in
  Python, so `true` would have been read as a one-day window and `false` as a zero-day one, and a
  zero or negative value is below the documented minimum of one day. A negative window puts the
  retention cutoff in the *future* and marks effectively every swept file as past retention. A
  rejected value is reported as `invalid: <value>` in `user_setting_days` / `managed_setting_days`
  and the documented default stands.

- **An entry holding a secret-bearing file is classified by its contents, not by its own name.**
  Entry-level surfaces came from `SURFACE_TABLE` keyed on the top-level directory name alone.
  `ide/*.lock` is in the never-read list and every row under `ide/` was promoted to `secret`, but
  `ide` has no table row, so the entry line a reader scans first read `unclassified`, with the
  milder `unclassified-report-only` verdict, over rows that were all `secret`. A `secret` member
  now promotes its entry to `secret` (verdict `keep`) and the note carries the *count* of such
  files, so a mixed tree promoted by a couple of vendored `*.pem` bundles can be read against the
  entry's `files` field rather than assumed secret throughout.

- **The recent-writer cutoff is compared at the precision it is stored.** `FileRow.mtime` carries
  second precision while the cutoff carried microseconds; `.` (0x2E) sorts after `+` (0x2B), so a
  file written inside the window but during the cutoff second compared *lower* than the cutoff and
  was silently dropped from the behavioral-activity evidence. Same fix, and the same reason, as
  the rollup cutoff already applied.

### Changed

- **`plugin.json` now describes eight skills.** The description enumerates `audit-install-state`
  alongside the existing seven; `docs/CATALOG.md` regenerates from it.

## [0.28.6]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.28.5]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `skills/observability/context/output-format.md`: Claude Code computing its own dollar figures
    from token counts at standard list rates, the basis for the fixed Token / cost caveat line
    (costs reference).

## [0.28.4]

### Changed

- **`skills/plugins`: an in-session `/plugin` install can now activate itself, and the reload
  guidance says why that does not apply here (#2176).** Claude Code 2.1.221 made the install summary
  report `Plugin is now active.` or `Run /reload-plugins to activate.`, where the second happens
  "because activating it would invalidate the prompt cache or because the activation attempt failed"
  (`code.claude.com/docs/en/discover-plugins`, fetched 2026-08-10); before that release "no install
  took effect in the current session until you ran `/reload-plugins` or restarted". Read naively, that
  reads like this skill's closing reload guidance is now over-cautious. It is not, and
  `context/scope-semantics.md` now records the reason rather than leaving a future reader to relax it:
  `sync` installs with the `claude plugin install` shell command, which "doesn't run in a session, so
  Claude Code loads the plugins it installs the next time you start Claude Code, or when you run
  `/reload-plugins` in a session that's already open". The activation line matters only when reading a
  user's own `/plugin` summary, and its prompt-cache branch is the same condition `--force` exists for.

## [0.28.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.28.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token the
  payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.28.2]

### Fixed

- **Shared `hook-utils.sh`: `env -S` / `--split-string` no longer hides a whole command from the
  git guards (#2124).** `-S` exists so a shebang line can pass OPTIONS to env
  (`#!/usr/bin/env -S -i prog`), so the words it splits out are env's own arguments. The resolver
  spliced them back into the scan but resumed at the COMMAND dispatcher, which read a leading
  option in the split string as the command NAME and gave up: `env -S '-C <dir> git push --force'`
  resolved to no git at all, so every guard built on `hook::git_resolve_index` skipped the command
  unexamined. Parsing now resumes inside env's own option loop. That also keeps env's single chdir
  slot last-wins across the splice, so `env -C a -S '-C b git …'` reports `b`, matching GNU env.
  Synced from `lib/hook-utils.sh`.

## [0.28.1]

### Fixed

- **Shared `hook-utils.sh`: a NUL byte inside a payload value no longer makes `hook::jq_fields`
  come back empty (#2120).** The helper delimits its batched fields with NUL, and a JSON string may
  legitimately encode one. A `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
  byte, the read split that value in two, the cardinality check saw one value too many, and the
  helper returned non-zero, which every caller treats as "skip", so the hook exited without doing
  its work. Each value is now NUL-stripped INSIDE the jq filter, so the delimiter provably cannot
  occur in a value. Stripping is not a lesser alternative to an encoding scheme, it is the only
  representable behavior: a bash variable cannot hold a NUL byte, and the per-field command
  substitution this helper replaced dropped the byte and kept the rest of the value, so content
  AFTER a NUL is returned and scanned exactly as it was before the batching. Synced from
  `lib/hook-utils.sh`.

## [0.28.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.27.6]

### Fixed

- **`lanes`: the launch-commit marker is keyed in the repository it describes, so staleness
  detection survives a SHA-256 checkout (#1383).** `git hash-object` digests with the object format
  of whatever repository it resolves, and the launcher called it unscoped, keying on the CALLER's
  format while taking the toplevel from the repository `--repo` names. Reached from a SHA-1 working
  directory, a SHA-256 target produced a 40-character key, while `lanes/context/refresh.md`'s probe
  runs inside that checkout and computed the 64-character one: the launcher wrote its marker to a
  directory the probe never reads, and staleness detection was off with nothing to show for it. The
  comment above the key claimed both sides agreed because both call `git rev-parse --show-toplevel`,
  which settles the path and says nothing about the digest. Both digests are now taken with
  `-C "$REPO"`. `restart-consumer.sh` derived its ledger key the same unscoped way and is fixed with
  it; the hand-recompute snippets in the README, this changelog, and `refresh.md` already run inside
  the target repository and were correct as written.

- **`lanes`: a lane that sets an empty stop-gate marker disables that channel instead of falling
  through to the user's (#1865).** The option read ended `select(type == "string") ] | last //
  empty`, which prints nothing for an explicit `""` and nothing for an absent key, so the launcher
  could not tell the two apart, and dropped `--marker` for both. The arm record then carried no
  marker at all, and the gate's precedence (managed ▷ arm record ▷ user settings ▷ default) walked
  past it to the user-level marker, where a marker file left over from another lane can authorize a
  stop this lane never signaled. A `v:` prefix now carries "the lane set this" through the shell, so
  an explicit empty value reaches the helper. The sentinel is deliberately not symmetric: the gate
  substitutes the default token for an empty sentinel, so recording one would only shadow the
  user-level value without changing which token is matched.

- **`lanes`: the stop-gate arm id reaches only the autonomy installs that asked for it (#1865).**
  Arming keyed off an any-quantifier over the `autonomy` / `autonomy@*` namespace, then injected
  `lane_stop_gate_arm_id` into every entry in it, so one install requesting the gate had the id
  written into siblings that did not, and the option read likewise took its last match from any
  entry rather than a requesting one. The gate never treats this channel as a trusted verdict in
  either direction, so an id landing on an entry set to `false` was not overriding that `false`;
  what it did was mark installs the lane never asked to arm, leaving the settings handed to `claude`
  an inaccurate record of what was requested and letting a non-requesting entry's marker reach the
  arm call. One shared filter now defines "an entry that requested the gate", and detection, option
  extraction, and injection all use it. Arming every discovered helper script is unchanged and
  deliberate.

## [0.27.5]

### Fixed

- **README: the "copy the reference sink into your repo" wiring form now names its
  `hook-utils.sh` dependency.** The sink `source`s `hook-utils.sh` from its own directory, so the
  documented bare copy failed at startup (`No such file or directory`), found dogfooding the
  wiring in the marketplace repo itself (#2021 line 5 disposition). The README now says to copy
  `hook-utils.sh` alongside or repoint the copy's `source` line.

## [0.27.4]

### Changed

- **`observability`'s report skeleton uses `<model>` placeholders in its token/cost table.** The two
  sample rows carried real model IDs, which read as data rather than as a template and date the
  skeleton as models turn over. They now match the `<model>` convention the Cache health table
  immediately below already used.

## [0.27.3]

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

## [0.27.2]

### Fixed

- **`plugins` no longer treats `$HOME` as project context when the shell and the OS spell it
  differently.** The exclusion that keeps `$HOME` out of project scope compared `pwd -W`'s native
  path against `$HOME` exactly as the environment carried it. Those are the same directory in two
  spellings, and an MSYS mount alias carries no drive letter for the normalizer to reconcile, so
  `/tmp/x` never matched the `C:/…` reported for it. The exclusion silently failed and
  `$HOME/.claude/settings.json` was read as the project map, duplicating the user map. Both sides
  are now spelled by the same command before they are compared. Normalizing harder could not have
  fixed it: the two inputs disagreed before the normalizer saw them.

  Both spellings go through `builtin cd` / `builtin pwd`, extending the shadow discipline the
  script already applies to its own directory resolution. An exported `cd` that returns success
  without moving would otherwise resolve `$HOME` to the cwd, collapsing every corroborated non-git
  project onto `$HOME` and stripping its project settings, the inverse failure, and a worse one.

## [0.27.1]

### Changed

- **`observability` marks the Token / cost dollar column as a list-rate estimate.** ccusage prices
  tokens at public per-token list rates while subscription usage is plan-priced, so the USD figures
  are an estimate, not a bill; [costs](https://code.claude.com/docs/en/costs.md) (verified
  2026-08-04) documents the same list-rate caveat for Claude Code's own locally computed figures.

### Fixed

- **`changelog` `status` no longer goes silent on the first release outside the CC 2.1 series.**
  The applied-versions scan grepped git log with patterns pinned to `v2\.1\.`, so a 2.2.x/3.x
  release would return nothing without erroring. The scan now matches any
  `CC v<major>.<minor>.<patch>` (`-E --grep="CC v[0-9]+\.[0-9]+\.[0-9]+"`), semantics otherwise
  unchanged; a skill-wide sweep confirmed no other file carries the series pin. Remaining
  `v2.1.x` literals are illustrative examples.
- **`changelog` fetch steps target the raw-markdown channel (`docs/en/changelog.md`), not the
  rendered HTML page.** The `.md` sibling is the smaller, chrome-free channel, 514,578 B against
  the rendered page's 2,696,671 B (~5x), measured 2026-08-04, and both carry the same 355
  releases. It buys no extra version depth: WebFetch truncates **both** channels identically, to
  the same 32 most-recent versions with a `[Content truncated due to length...]` marker, because
  its budget applies after HTML-to-markdown conversion. Reaching a deep version needs a
  range-scoped fetch or a direct `curl`, on either channel. Every fetch-source reference in the
  skill now points at the `.md` URL.
- **`lanes` no longer skips a lane whose effort is `ultracode`.** The launcher validated
  `lanes[].effort` against `low|medium|high|xhigh|max`, so `ultracode`, a documented
  `claude --effort` value since CC 2.1.203 (verified 2026-08-04 against
  [model-config](https://code.claude.com/docs/en/model-config#adjust-effort-level)), made the
  lane silently unlaunchable. The valid set now includes it, gated on the installed
  `claude --version` meeting that floor: below it the CLI rejects the value outright (`Unknown
  --effort value 'ultracode'`) and starts the session at the default effort, so the launcher skips
  the lane rather than launching it at an unintended effort. That check runs in the shared
  launch-input preflight, which `restart` already performs BEFORE stopping, so a lane the gate
  refuses keeps running rather than being taken down and left down. The whole run shares one
  `claude --version` probe, and `--dry-run` keeps working with no CLI installed (the exemption
  `require_claude` documents): with no binary to probe, the preview reports the gate unevaluated
  instead of refusing a lane a real run may well launch.

## [0.27.0]

### Added

- **`observability` reports cache health, the one cost signal its store already carried and its
  report never rendered.** `cc_metrics` has always split `claude_code.token.usage` by `attr_type`
  into `input` / `output` / `cacheRead` / `cacheCreation`, and `read-routing.md` has always pointed
  historical token metrics at the query file, but no report section rendered the cache half, so it
  reached an operator only if they went looking for it by hand. The skeleton now carries a **Cache
  health** section and the routing table a question keyed to it, with the reading upstream supplies:
  a high read-to-creation ratio is healthy, and creation staying high turn after turn means
  something keeps changing the request prefix ([actions that invalidate the
  cache](https://code.claude.com/docs/en/prompt-caching#actions-that-invalidate-the-cache),
  verified 2026-08-04).

  **Its own section rather than columns on Token / cost**, because the two differ in both source and
  grain. Token / cost is ccusage-sourced per-model over a window; the cache split lives in the OTEL
  store, and the pre-existing token-usage query is latest-session-scoped with no model dimension.
  Widening that table would have mixed two sources silently and rendered a per-model row from
  session-grain data. So this ships a **new per-model windowed query** rather than reusing the
  existing one, verified by execution against a live OTEL store, not composed from the schema.

  **Hot tier only, for a reason worth recording:** `cc_metrics_cold()` raises `IO Error: No files
  found that match the pattern …` when the cold tier holds no parquet yet, so a hot+cold union
  would break on any store that has not aged. The query file now says so where the union pattern
  is documented.

  **Reported at `INFO`, deliberately ungraded.** Every other numeric signal in this skill carries a
  severity band, and this one does not: upstream states the direction without a threshold, so a
  `HIGH`/`MEDIUM` cutoff would be a number this repo invented and then cited as if sourced. That
  rule sits in Rendering rules, outside the skeleton's fence. A directive placed inside it would
  be emitted verbatim into the operator's report. The invalidation causes stay behind the pointer
  rather than being enumerated into a list that drifts as the harness adds actions.

## [0.26.0]

### Changed

- **`lane-launcher.sh` arms the autonomy lane-stop gate at launch, fail closed (#1784).** The
  gate (autonomy 0.12.0+) no longer honors the bare `CLAUDE_PLUGIN_OPTION_*` environment, which is
  the only form a `--settings`-delivered option ever reaches a hook in, so passing
  `lane_stop_gate_enabled` through the lane's `settings` object alone would leave the lane silently
  ungated. A lane whose settings request the gate
  (`pluginConfigs["autonomy[@…]"].options.lane_stop_gate_enabled == true`) is now ARMED before
  launch: the launcher generates a random arm id, runs the autonomy plugin's
  `hooks/lane-stop-gate-arm.sh` (which records the lane's sentinel/marker config under autonomy's
  own install-derived data directory), and injects the id into the launched `--settings` as
  `lane_stop_gate_arm_id`. A gate-requesting lane that cannot be armed is **skipped with an error**
  rather than launched ungated, whether the helper is missing (autonomy not installed or
  pre-0.12.0), the arming errored, or managed settings vetoed it. The operator is present at
  launch, so failing closed there is cheap, while the hook itself stays fail-open at stop time. Helper discovery anchors on the
  launcher's own `plugins/cache` install path (never `CLAUDE_CONFIG_DIR`/`HOME`, which a watched
  repo's `env` block reaches, exactly the redirect this design closes); the new
  `--gate-arm-script FILE` flag overrides discovery for tests and dev checkouts. `--dry-run`
  previews the arming without writing anything. Lanes without a gate request launch exactly as
  before.

  On a machine carrying more than one autonomy install, **every** discovered helper must arm or
  the lane is skipped. Each install writes into its own install-derived store and the launcher
  cannot tell which one the session will load, so accepting a partial arm would launch a lane
  carrying an id its own gate resolves to nothing, ungated, with only a stale-arm notice to show
  for it. The preflight that checks helper presence reads discovery through a command substitution
  rather than `… | grep -q .`: under `pipefail` the `grep` exits on the first line and the producer
  takes SIGPIPE on its next write, so exactly those multi-install machines would read as "no helper
  found" and be refused a gate-requesting launch outright.

## [0.25.1]

### Changed

- **The `@path`-as-body rule now records that an inlined upsert enforces it mechanically, not on
  trust, and corrects which consumer the failure actually deceives (#943).** The rule's closing
  paragraph claimed the prose was "the only thing standing between" an inlined upsert and a silent
  observability fail-open. That is no longer true: every lane that inlines the `gh api` upsert
  now carries three checks in its own block: a pre-write body gate, a check of the write's own exit
  status, and a post-write read-back of what the write stored. Those lanes are
  `source-control:babysit-loop`, `work-items:work-loop`, and `work-items:attend-queue`. The
  paragraph states which guarantees travel inline
  (those three) and which do not: the 64 KiB cap, the body-file containment checks, retries, and this
  script's distinct non-zero exit codes. An inline branch always exits 0 and reports through stderr,
  so a caller cannot detect a failed cycle from its exit status. It also names the limits an inline
  block inherits rather than fixes: a PATCH that succeeds while storing the previous body still
  verifies, and the read-back proves *some* well-formed telemetry is present, not *this* cycle's.
- **Corrected: `morning-brief` is not the check a degraded telemetry body deceives.** The rule said a
  freshness check "passes over a blind lane". Verified against `morning-brief.sh`'s `print_telemetry`:
  it parses `lane:` and `last-cycle:` out of the comment BODY, so an `@path` body carries no `lane:`
  field and the lane disappears from the report entirely rather than reading as healthy. What a
  degraded body deceives is any consumer keying on the comment's timestamp instead of its body. The
  timestamp moves on every successful write regardless of content. The rule now attributes the
  failure that way rather than naming a sibling reader that would in fact surface it.

### Fixed

- **`lanes`: a lane field whose JSON value is `false` is no longer read as an absent field (#1784).**
  Both field readers in `lane-launcher.sh` used jq's `//` alternative operator, which fires on every
  FALSY value rather than on absence. A lane configured `"settings": false` therefore yielded
  `empty`, reached bash as `""`, and, because `validate_launch_inputs` guards its "settings must be
  a JSON object" check on `[[ -n "$settings" ]]`, that type check never ran at all: the lane launched
  with `--settings` silently omitted, no error, nothing for the operator to see. `lane_json_field` now
  tests presence with `has`, so `false` reaches the type check and the lane is skipped with the error
  that was already written for it. The scalar reader had the same collapse for `name`/`model`/
  `effort`/`prompt` (a mistyped `"effort": false` launched a lane with no effort), so those fields are
  now typed once at config time and a non-string value is a config error alongside the existing
  duplicate-name and path-traversal checks. An explicit `null` stays the JSON spelling of "no value"
  and remains equivalent to an absent field in both readers.

## [0.25.0]

### Changed

- **`telemetry-upsert.sh` accepts the writer-identity marker suffix (#1295).** The marker charset
  gains `@`, so a marker can name one *writer* (`<lane>@<instance>`) rather than a lane type, the
  loop-lane convention's fix for concurrent instances of one lane sharing, and clobbering, a single
  telemetry comment. This script is that convention's interim home, so a marker shape its validator
  rejected would have left the contract and its executable owner disagreeing. `@` is added to
  **both** lookaround classes in the two-tier detection's fallback as well, for exactly the reason
  `-` is already in them: without it, `lane:x` matches inside `lane:x@laptop-a` and would adopt that
  instance's comment, the boundary rule one level down from the `lane:triage` /
  `lane:triage-old` prefix collision it already guards. Two cases cover the new boundary in both
  directions, plus one asserting a suffixed marker validates at all.

### Fixed

- **`restart-consumer.sh` would have gone silently blind on suffixed markers.** Its per-lane
  `telemetry.marker` binding matched a comment by exact marker equality, so once lanes carry
  `<marker>@<instance>` no bound lane's comment would match. The consumer would report `no-state`
  forever and restart nothing, the worst failure shape for an unattended relaunch trigger. A bound
  marker now names a lane **type** and matches every writer instance of it, with the same trailing
  boundary that keeps `work-items:work-loop` from adopting `work-items:work-loop-v2`. A new optional
  `telemetry.instance` key pins one instance, as does writing the suffix into `marker` itself. The
  scan also no longer stops at the first matching comment when that comment is not asking: with
  several instances writing to one issue, a quiet sibling appearing first would otherwise mask a
  later instance's live restart request. What an unpinned binding does with a suffixed writer's
  request is *report* it: the run records `unbound-instance` naming the asking writer and
  relaunches nothing, because an instance-suffixed comment is some machine's writer and consuming
  it unpinned would relaunch the locally configured lane on **every** stopped consumer sharing the
  issue, sibling instances started by a request none of them owns. Only the pinned instance's
  comment, or the legacy un-suffixed one, is actionable.

## [0.24.4]

### Fixed

- **`lanes` and `observability` load again when invoked from a worktree-isolated agent (#1687).**
  Four `## Pre-computed context` lines carried genuine shell expansion: `lanes` line 16's
  `$(claude --version)` and line 19's `$c` / `${CLAUDE_OPS_LANES_CONFIG:-…}` / `$(git rev-parse …)`,
  `observability` line 19's `$f` / `$(…)` and line 21's `$d` / `${CC_OTEL_STORE:-…}`. The harness
  composes that whole block into one shell invocation, and the worktree-isolation Bash guard refuses
  any `$`-expansion, so the block failed and the skill never loaded. `lanes` line 16 is now the
  `$`-free `claude --version 2>/dev/null || echo "MISSING (required)"`; the other three hoist their
  logic into two bundled scripts, `skills/lanes/scripts/probe-lane-config.sh` and
  `skills/observability/scripts/probe-observability-state.sh` (`--hook-events` / `--otel-store`),
  invoked through `${CLAUDE_PLUGIN_ROOT}`, which the harness substitutes into a literal path before
  any shell sees it, so the replacement lines carry no `$` at all. Path resolution, env overrides
  (`CLAUDE_OPS_LANES_CONFIG`, `CC_OTEL_STORE`), and every output string are unchanged and covered by
  equivalence tests that diff each script against the line it replaced. **One output shape did
  change:** the `claude CLI:` line now reads `2.1.220 (Claude Code)` rather than
  `present (2.1.220 (Claude Code))`, same information, no `present (…)` wrapper. `observability`
  line 20 (`OTEL collector :4318`) was already plugin-variable-only and is untouched.

## [0.24.3]

### Fixed

- **`plugins` skill: `sync` Step 1 no longer claims to self-heal, and states what to do when the
  refresh fails (#1764, F1).** `claude plugin marketplace update` is known to fail against an
  existing non-empty marketplace directory
  ([anthropics/claude-code#76129](https://github.com/anthropics/claude-code/issues/76129), open),
  and Step 1 documented no behavior at all on a non-zero exit in single/default mode. Only `all`
  mode and Step 3 had inline-failure prose. Step 1 now says the refresh is attempted rather than
  guaranteed, cites the upstream bug, and directs a failure to "Action needed" with the catalog
  reported as possibly stale instead of current. Catalog-dependent mutations (Step 4 installs,
  Step 5 enable-state) are deferred for that marketplace until a run where the refresh succeeds.
  Stale catalog metadata must not drive installs or enables. Cache surgery stays out of scope; the
  named staleness diagnostic is `git ls-remote origin HEAD` against the local `HEAD` (genuinely
  read-only, unlike a plain `git fetch`, which writes `FETCH_HEAD`, remote-tracking refs, and objects).
- **`plugins` skill: `sync` now says where the report's `<old> → <new>` versions come from (#1764,
  F3).** The report format mandated a per-plugin version pair that no step instructed capturing.
  A new "Version capture for the report" section fixes three sources in precedence order and
  forbids synthesizing a value: `<old>` from the pre-mutation snapshot the Concurrency section
  already requires, `<new>` from the update call's own output, and a post-sweep re-read as fallback.
  The fallback is explicitly second because `claude plugin update`'s help says "restart required to
  apply" and this skill has not established when the CLI writes `installed_plugins.json`; if that
  write is deferred, a post-sweep re-read would report no change for a plugin that did update.
- **`plugins` skill: the TOCTOU gotcha now covers catalog content, not just installed/enabled state
  (#1764, F2).** A refresh landing mid-session rewrites the catalog, so two reads within one session
  can legitimately disagree on plugin count, which is why diffing `fleet-state.sh`'s catalog
  against a separately-read raw `marketplace.json` is not a valid staleness check, and why a
  mismatch is not evidence of an enumeration bug.
- **`fleet-state.sh`: a non-git working directory no longer manufactures project context (#1764,
  F4).** `PROJECT_ROOT` fell through to bare `$PWD` whenever `CLAUDE_PROJECT_DIR` was unset and cwd
  was not a git tree, so the "project" settings read became whatever `.claude/settings.json` sat
  under cwd, which in `$HOME` is the user settings file itself, and an install record whose `projectPath`
  equaled that directory would be promoted to `currentProject: true`. Project context now resolves
  from `CLAUDE_PROJECT_DIR`, a real git toplevel, or, because Claude Code does not require a
  repo, a non-git cwd corroborated by its own `.claude` directory, with `$HOME` always excluded
  (its `.claude` is user scope); an uncorroborated cwd stays an empty root, and the downstream
  reads were already guarded for it.
- **`plugins` skill: the action-router table reads as an index again (#1764, F5).** The `sync` row's
  Description spelled out the full six-step chain, complete enough that a session could execute the
  action without opening `context/sync.md`, which is how F1's and F3's gaps went unnoticed during a
  live run. Descriptions now name territory only, above an explicit instruction to read the linked
  detail file before executing.

## [0.24.2]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and necessary: when the project root
  itself lives under temp, as in a `mktemp -d` fixture checkout, which is how this repository's own
  hook suites run, its files are still accepted. Temp roots come from `TMPDIR` / `TMP` / `TEMP` plus the
  POSIX defaults, canonicalized through the same pipeline the membership comparison already uses.
  Synced from `lib/hook-utils.sh`.

## [0.24.1]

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

## [0.24.0]

### Added

- **`morning-brief` reports findings stranded on merged pull requests (#1777).** A review that lands
  *after* a merge had nowhere to go: the ruleset's `required_review_thread_resolution` is a
  merge-time predicate that already passed, the babysit lane works only *open* pull requests, and
  nothing on a merged pull request surfaces its open threads. Six findings, one of them P1, posted 46
  seconds after #1720 merged sat unread for a day, and were found only because a later session
  happened to audit the merge batch.

  The new section compares each unresolved thread's first-comment timestamp against the pull
  request's `mergedAt`, so it reports **only** threads that could never have been seen by the gate;
  a thread predating the merge is an ordinary unresolved thread and is excluded. Findings are
  collapsed to one line per pull request at that pull request's **worst** severity with a count, so
  a P0 beside advisory findings can never be softened, and one noisy pull request cannot bury the
  rest. The window is `--stranded-days` (default 3), wide enough to cover both slow bot review and
  an operator-absent weekend.

  Run against this repository on its first live invocation, it immediately surfaced four further
  stranded findings on other merged pull requests, including a P1 recording that a shipped plugin
  cell never reached installations, so this is a standing leak, not a one-off.

  Severity is read from the **structured marker only**, the badge alt-text, the shields badge URL,
  or a leading bracket, never from body prose. A body-wide substring test falsely promotes a P2
  titled "Preserve P1 labels", and any finding that merely discusses `CRITICAL` or `SECURITY`.
  Ranking is numeric rather than lexicographic, because `"--"` sorts before `"P0"` as a string: an
  unclassified thread sitting beside a genuine P0 would otherwise collapse the pull request to
  `[--]` and hide it.

  A thread connection that **truncates** is reported as a partial read. `--paginate` follows only
  the outer cursor, so a pull request with more than 100 review threads would be silently cut
  short, and a partial read that renders as an all-clear is the same failure the section exists to catch.

  The section **fails loud rather than clear**. A GraphQL error document is well-formed JSON that
  simply carries no `data`, so an unread API would otherwise extract to an empty list and render as
  "every merged PR in the window is clear", an all-clear asserted from an answer never received,
  which is the same fail-open shape the section exists to catch. Caught during development when a
  rate-limit error did exactly that; an API error now says explicitly that it is not an all-clear
  and prints the message.

## [0.23.2]

### Fixed

Six review findings raised on #1720 forty-six seconds *after* it merged, so they were never triaged
(#1759). All are in `lanes/scripts/restart-consumer.sh`.

- **A broken lock store reported as a held lock.** An ignored `mkdir` failure fell through to the
  contention branch: the absent stamp read as zero and the run reported `lock-held` with exit 0. An
  unattended consumer with a mistyped path, a permissions problem, or an unavailable volume would
  **never process a lane while Task Scheduler recorded successful ticks**. `acquire_lock` now
  separates "the store is unusable" (exit 4, loud) from "another run holds it" (exit 0, routine).
- **A lock reclaimed on age alone.** A legitimate run outliving the one-hour bound had its live lock
  removed, letting a second run enter the relaunch span concurrently, reachable because
  `lane-launcher.sh` performs an unbounded `git pull --ff-only` and marketplace update before launch.
  The holder now records an owner PID, and age only gates *when to ask*; liveness decides.
- **Offline telemetry parse failures swallowed.** An unconditional `return 0` after the fixture-read
  `jq` turned a missing, unreadable, or malformed `--telemetry-json` into a successful empty read,
  reported as `no-state`, indistinguishable from "the lane did not ask". The offline branch now
  carries the same contract the network read already had.
- **An unwritable ledger reduced to a warning.** The breaker counts attempts by querying the ledger,
  so an attempt that could not be recorded was invisible to `--max-restarts`: a launcher that kept
  failing was retried on every polling tick forever. Writability is now proved *before* the relaunch,
  and a failed append fails the lane instead of warning past it.
- **Liveness read from a stale snapshot before mutating.** The session list is loaded once per run,
  so a lane started since, by a concurrent operator invocation, still read as stopped, and
  `lane-launcher.sh restart` *stops* a running lane before relaunching. A healthy session could be
  interrupted despite the documented "not currently running" predicate. The predicate is now
  rechecked against a fresh list immediately before the mutation.
- **A reused PID could masquerade as the lock owner.** `kill -0` proves only that *some* process
  holds that number, and after the reboot this reclaim path exists to handle, the number is very
  likely reused, which would wedge every later tick exactly as before. The lock now records a boot
  identity beside the PID: a lock from a previous boot is reclaimed regardless of who holds its PID
  now, and where no boot identity is available a live PID may only *defer* the reclaim, never defer
  it past a hard 24-hour ceiling.
- **The fresh liveness re-check failed open.** A transient `claude agents --json` failure made the
  `&&` condition false and fell through to the launcher on the stale snapshot, reintroducing the
  race the re-check exists to prevent. A failed re-read is now an error that skips the mutation.
- **A post-launch ledger failure was still invisible.** The pre-flight probe cannot cover storage
  that disappears *during* the launcher's unbounded work, so a relaunch could succeed while its
  breaker row silently failed to persist and later ticks restarted the lane again. The outcome
  append now fails the lane even when the restart itself worked.
- **`print-schedule` dropped behavior-affecting options.** A non-default `--config` or
  `--target-repo` was absent from the emitted schtasks, logon, cron, and offline forms, so the
  scheduled invocation silently fell back to `<repo>/.work/lanes.json` and the checkout's own
  repository, a different lane configuration and a different telemetry repository than the command
  that generated it. All four forms now carry them; a defaulted option is still omitted.

## [0.23.1]

### Changed

- **`morning-brief`/`observability` scripts annotated for the
  shell-portability-lint gate's newly-active `date -d` class (#1510).** The
  gate (#1491) began enforcing GNU `date -d` usage repo-wide; this plugin's
  `morning-brief.sh` `to_epoch`/`from_epoch` helpers and the
  `observability` skill's `clean.sh` cutoff-timestamp resolution are
  already-correct dual-dialect code (GNU `date -d` tried first, BSD
  fallback in an `else` branch or a separate statement) but not
  same-line-guardable, so each `date -d` call site now carries a
  `portability-ok:` annotation documenting why. No behavior change.

## [0.23.0]

### Added

- **`lanes consume-restarts`: the lane restart-request consumer (#1653).** A loop lane that
  hits its cycle budget or the `/loop` seven-day expiry writes a `restart_request` into its
  telemetry state block and stops; nothing consumed that field, so every budget or expiry hit
  was a terminal manual-restart state. `scripts/restart-consumer.sh` (new `consume-restarts`
  action on `/claude-ops:lanes`) reads each configured lane's telemetry and relaunches the
  stopped lanes that asked, through `lane-launcher.sh restart`, so each lane's prompt, model,
  effort, and settings (autonomy tier) come from the existing lane config. Meant to run
  unattended on an OS-owned schedule (Task Scheduler / cron): `print-schedule` emits the
  registration and removal commands; registering them stays an operator action. Guardrails: a
  telemetry comment is a signal, never a target (only operator-configured lanes can be
  relaunched; nothing from a comment is interpolated into a command); a per-lane circuit
  breaker (default 3 restarts per rolling 24 h) that **fails closed**: a run ledger that does
  not parse reports the budget as spent, with a warning, rather than silently restoring the
  full budget on exactly the file a crashed writer left behind; a not-currently-running
  predicate that makes the consumer self-clearing without editing another writer's comment;
  and an mkdir-atomic **cross-process lock** held across the whole read → decide → relaunch →
  append span. The lock is required rather than defensive: the emitted registration is two
  scheduled tasks (a poll and an `ONLOGON` companion) that both fire at logon, and Task
  Scheduler's instance policy is per task, so without it both runs read the same breaker count
  and one lane name ends up with two background sessions. A run that cannot take the lock
  skips cleanly (exit 0, `lock-held`); a lock left by a hard-killed run ages out. A telemetry
  read that ERRORS is its own `api-error` decision, never conflated with `no-state` ("the lane
  did not ask"). Observability: a JSONL run ledger under the plugin data dir recording
  incidents only, not the routine per-tick decisions, which on a 15-minute schedule would
  grow the breaker's own input by hundreds of rows a day forever, plus the consumer's own
  sentinel-marked telemetry comment in the `morning-brief.sh` format, posted by default to the
  issue that reader resolves (its own title search, reused), so a schedule that stops firing
  surfaces as a STALE lane in the morning brief. `check` is read-only in fact as well as in
  contract: it takes no lock and writes no ledger, which is what lets the documented Verify
  step tell a correctly-registered `run` schedule from a `check`-only one. Design record and
  labeled UNVERIFIED items: `skills/lanes/context/restart-consumer.md`.
  - **The circuit breaker bounds relaunch ATTEMPTS, not successes.** `restarted` and `failed`
    rows both spend budget. Counting only `restarted` left the breaker permanently closed on
    exactly the failure it exists for, a launcher that exits non-zero, or one that returns
    success while the background lane never appears (the UNVERIFIED Windows
    scheduler-spawn hazard this consumer confirms rather than trusts), so every tick would
    re-attempt a pull, a marketplace refresh, and a launch, indefinitely. The pre-launch read
    failures (`error`, `api-error`) stay ledgered but uncounted: a transient forge outage must
    not spend a lane's restart budget.
  - **A failed issue lookup is an `api-error`, not a routine `no-telemetry` tick.**
    `resolve_issue_by_title` piped `gh issue list` into `jq`, so an unreachable or unauthorized
    forge became an empty result and read as "no issue carries this title". An unattended
    consumer stayed apparently healthy while never observing that lane's request. It now
    returns non-zero on the list failure, and the caller records `api-error` and flags the run,
    matching what `lane_comment_bodies` already did for the comment read.
  - **The target repo resolves from the checkout directory.** `gh repo view` takes an
    `[<owner>/]<repo>` argument and parses a leading path segment as a HOST, so passing the
    absolute checkout path made the default (no `--target-repo`) path, the one every generated
    scheduled command uses, exit 4 before reading any request. The repo is now selected by
    running the command in `$REPO`.
  - **The published telemetry comment no longer carries the absolute ledger path.** A default
    data dir embeds the operator's home-directory user name and a `--data-dir` override can
    carry internal host or organization names, all of which the comment made as visible as the
    repository is. It now names the file relative to whatever data dir the reader's own machine
    resolves.

## [0.22.1]

### Fixed

- **Shared `hook-utils.sh`: a path spelled as a Windows 8.3 short name now canonicalizes to the
  same physical path as its long spelling (#1636).** `hook::physical_path` canonicalized with
  GNU realpath, which under Git Bash resolves symlinks but leaves 8.3 short names (`KYLESE~1`)
  unexpanded, so a short-form path, the shape Claude Code's own scratchpad paths take, read
  as a different path than its long form everywhere the canonicalizer's output is compared. The
  lib now expands short names on Windows/MSYS hosts (new `hook::expand_8dot3`, via `cygpath -l`)
  on the resolver's success path, and only when the expanded form actually differs. A
  legitimate long name containing `~` passes through untouched. 8.3 generation is a per-volume
  property (`fsutil 8dot3name query`), so the mismatch was live only on volumes that generate
  short names. For this plugin that means the path-membership validation in
  `claude-ops-paths.sh` no longer rejects an in-project path over its spelling, and
  `claude_ops::repo_slug` derives one slug per repository instead of a second, divergent slug
  for a short-form spelling of the same root. Synced from `lib/hook-utils.sh`.

## [0.22.0]

### Added

- **`lanes`: `telemetry-upsert.sh` refuses a degraded telemetry body before it writes it, then
  confirms what landed (#952).** The gate is pre-write: the caller's body is rejected with exit `3`,
  having made no API call at all, if it begins with a literal `@` or falls under a 16-byte floor.
  This guards the #943 defect class: a caller that composed an `@path` string as its body content,
  meaning the file, posts the literal path text, and because the comment's timestamp still moves the
  telemetry surface looks fresh while carrying no data, an observability fail-open no freshness check
  can see. Catching it before the `POST`/`PATCH` means nothing degraded is ever published to a public
  tracking issue, and there is no window in which a reader finds one. The wrapper's own plumbing
  cannot commit the mistake (it reads the body into a shell variable before any `gh` call), so the
  gate exists for the body TEXT a lane hands it. After the write the comment is re-read through a
  separate `GET` and the same assertions re-run against what a reader will actually find, plus the
  marker sentinel. That pass is scoped honestly: because the sent body was already cleared and the
  `GET` targets the id just written, it sees only what happened to that comment afterwards: a
  mangled store, a concurrent writer stripping the sentinel, a deletion. A failure exits `6`
  naming the comment's URL. It cannot detect that detection resolved the wrong comment, and editing
  another user's comment is not its job either (that `PATCH` 403s and exits `5`). The create/update
  response echo is deliberately not trusted in place of the re-read: it proves the request was
  accepted, not what landed. An unreachable `GET` is retried once and then reports the cycle
  UNCONFIRMED rather than known-bad. A check that could not run is not a check that disagreed. It
  carries `gh`'s own error text (bounded) and branches its verdict on it: a `404` says the comment
  is NOT RETRIEVABLE, whether deleted, its issue deleted, or the token's read access lost, which rules out
  the "probably intact" reading that anything else (a `403`/`429` secondary rate limit) keeps. The
  retry is a network-blip guard only. It does not honor `Retry-After`, so a secondary rate limit
  outlasts both attempts by design. Capturing that error text is a diagnostic and never the thing
  that fails a good write: an unwritable `TMPDIR` degrades to no capture rather than turning exit
  `0` into exit `6`. One limitation is stated rather than papered over: the read-back asserts
  properties, not that the body changed, so a PATCH that silently no-ops still verifies and a stale
  comment reads as a good cycle; freshness belongs to the reader (`morning-brief`), not here. There
  is no `--no-verify` opt-out; this script is driven by lane prompts, so an escape hatch would be
  reachable by the same caller the gate exists to catch.
- **`lanes` doctrine: the `@path`-as-body anti-pattern is stated once, in the skill.** Telemetry and
  comment bodies are passed as file contents or piped, never as an `@path` string interpolated into
  a body value: `gh issue comment --body @path` and `gh api -f body=@path` send the literal text.
  Reading from a file takes `gh issue comment --body-file`, or `gh api -F`/`--field key=@path`.
  `gh api` has no `--body-file` flag at all. The rule covers the `gh api` upsert a lane inlines as
  well as the wrapper, because an installed plugin cannot invoke a sibling plugin's script and an
  inlined upsert carries none of the wrapper's body checks.

### Changed

- **`telemetry-upsert.sh` now rejects bodies it previously accepted (#952).** A body beginning with
  a literal `@`, or shorter than 16 bytes, exits `3` instead of being posted. Both shapes are the
  #943 fail-open rather than legitimate telemetry, so the rejection is the point, but a caller
  passing either today changes from a silent success to a hard failure. The `@` rule is positional,
  so a body whose FIRST line is a GitHub @mention is rejected too: lead with a telemetry key and put
  mentions on a later line. No in-repo caller is affected: nothing invokes the wrapper yet, by
  design (routing the operator loop-prompt through it is #943, out-of-repo).

### Fixed

- **`telemetry-upsert.sh` no longer exits `1` after a successful upsert whose API response carried
  no `html_url`.** The trailing `[[ -n "$html_url" ]] && printf …` was the script's last command, so
  its false branch became the exit status.

## [0.21.6]

### Fixed

- **Shared `hook-utils.sh`: a large tool payload no longer makes this plugin's hooks silently
  skip (#1563).** `hook::buffer_stdin` read the hook payload with `read -d ''`, which consumes a
  pipe one byte at a time (~32 KB/s on Git Bash), so the `stdin_read_timeout` bound was really a
  ~64 KB throughput ceiling rather than the stall detector it was written to be. Past that ceiling
  the read returned a truncated payload and rc 1, and this plugin's hooks took their `|| exit 0`
  branch: the hook did not run at all, with no diagnostic, on exactly the large writes it was
  most wanted for. The read is now chunked (`read -N`), which bash satisfies with block reads, and
  the bound became a true idle bound: `read -t` is a deadline for the whole requested read rather
  than an inactivity timer, so a timed-out read that nevertheless returned bytes is now treated as
  progress: its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`.
- **`skill-usage-expansion-audit` could hang on a large payload.** It read `expansion_type` with a
  jq here-string. Bash fills a here-string's pipe itself, so a payload at or above the pipe capacity
  (65536 bytes) blocks the hook forever before jq is exec'd. The bounded stdin read used to reject
  anything that large before it got here; now that it does not, the call goes through
  `printf | jq` instead. Reproduced on the shared library's own equivalent call: a 65536-byte buffer
  hung indefinitely while 65000 returned immediately.

### Changed

- **`stdin_read_timeout` is documented as the idle bound it now is.** This plugin already exposed
  the option, and its README and manifest description both described it as bounding "how long each
  hook waits for its payload before failing open", a total read deadline. It is now an inactivity
  deadline: any byte resets it, so a producer that keeps emitting is bounded by Claude Code's own
  hook timeout rather than by this value, and the bound is read in four slices so a stall is detected
  within a quarter of the configured interval, except on a shell without fractional `read -t`
  (Bash 3.2, the macOS system shell), where the bound is read as one window and the detection can
  take up to two intervals. Documentation only: the configuration contract users
  read was materially misleading after the shared-library change above.

## [0.21.5]

### Fixed

- **`known-issues` contact links now point at the migrated documentation domain.** Anthropic moved
  the Claude Code docs from `docs.claude.com/en/docs/claude-code/<slug>` to
  `code.claude.com/docs/en/<slug>`; the three links in
  `skills/known-issues/context/issue-templates.md` still used the old host and survived only on a
  301. Each replacement was verified by fetching the old URL, observing the redirect, and
  confirming the target page's topic. The bare docs root does not redirect like the others (302 to
  `platform.claude.com`, then 307 to `code.claude.com/docs`), so it now points at the Overview
  page, which matches this repo's dominant `/docs/en/<slug>` convention.

## [0.21.4]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, no hook behavior change. Part of #1527 (`claude-ops-test-helpers.sh`).

## [0.21.3]

### Fixed

- **Shared `hook-utils.sh`: a bare or trailing unquoted `NAME=value` Bash
  command no longer leaks the assignment value into the privacy-safe
  telemetry/audit subject.** `hook::extract_bash_subject` stripped a leading
  `VAR=value` prefix only when a following command word consumed it, so a
  command whose LAST token was an unquoted assignment (e.g. `TOKEN=ghp_…`)
  survived to the subject and emitted `Bash:TOKEN=ghp_…` into
  `hook-events.jsonl` and any wired `HOOK_TELEMETRY_SINK`. This plugin's
  `permission-denied-audit` and `tool-failure-audit` hooks compute their
  subject through this helper, so the leak was reachable here. A resolved token
  still shaped like a shell assignment now bails to the bare `Bash` subject,
  matching the existing quoted-value bail (`VAR=x cmd` still reduces to
  `Bash:cmd`). Synced from `lib/hook-utils.sh`; the subject is
  telemetry/audit-only, so no audit hook's outcome changes.

## [0.21.2]

### Fixed

- **`plugins` skill's `converge.md` no longer overstates when `uninstall` needs `-y`.** It claimed
  any non-TTY `uninstall` requires `-y` "by the CLI itself." Verified against the live CLI (2.1.220)
  and current docs: `-y` only skips `uninstall`'s `--prune` confirmation, and this action's
  `uninstall` calls never pass `--prune`, so `-y` was never warranted here and adding it would only
  ever bypass a different, unused prompt, not Step 3's per-plugin confirm (#1410).

## [0.21.1]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.
  The recipe also now requires the reinstall to re-supply **every** key whose value should
  stay non-default, not only the key being changed: uninstalling drops the stored
  `pluginConfigs` entry, so an omitted key silently falls back to its manifest default.
  Record the current values before uninstalling.

## [0.21.0]

### Added

- **`lanes` skill: `lane-launcher.sh` now captures and persists the launch commit
  (`#792`).** `context/refresh.md`'s git staleness probe referenced a
  `<lane-launch-commit>` placeholder with no producer: the repo HEAD when
  `lanes start`/`restart` last ran was advisory-only, with no automated way to
  retrieve it. `lane-launcher.sh` now captures `git rev-parse HEAD` right after
  the pre-launch pull (a pure read, so it also previews correctly under
  `--dry-run`) and writes it, for every lane actually (re)started that run, to
  `<data-dir>/lanes/<lane>-launch-commit`. A lane `start` skips as
  already-running keeps its existing marker untouched. New `--data-dir DIR`
  option (default: the `$CLAUDE_PLUGIN_DATA` env var if set, else
  `~/.claude/plugins/data/claude-ops`, matching `check-all.sh`'s convention).
  `SKILL.md`'s invocation now passes `--data-dir "${CLAUDE_PLUGIN_DATA}"`
  explicitly. Per current
  [plugins-reference](https://code.claude.com/docs/en/plugins-reference#environment-variables),
  `CLAUDE_PLUGIN_DATA` is exported as a real env var only to hook/MCP/LSP
  subprocesses, not to a script a skill shells out to via the Bash tool, so a
  script-internal fallback alone would silently miss the marketplace-qualified
  data directory in a real session. The write is best-effort: a failure (or an
  unresolvable HEAD) warns on stderr but never fails an already-launched lane.
  `context/refresh.md` and `SKILL.md` now point the probe at the real marker
  file instead of the unfillable placeholder, with an explicit hex-only-input
  note for anyone who later sources the value from something other than `git
  rev-parse`, and a `tr -d '\r'` strip on the marker read (the repo's standing
  CRLF-hazard convention for any captured Windows value). New regression cases
  in `lane-launcher.test.sh` cover the capture/write, the
  skip-if-already-running case, `--dry-run` (preview only, no write),
  unresolvable-HEAD (best-effort, no failure), and the `$CLAUDE_PLUGIN_DATA`
  fallback.
  - The probe's `data_dir` is sourced from `SKILL.md`, which is the only surface
    where it resolves. Per
    [plugins-reference](https://code.claude.com/docs/en/plugins-reference#environment-variables),
    `${CLAUDE_PLUGIN_DATA}` substitutes inline in *skill and agent content* but is
    exported as a real environment variable only to hook and MCP/LSP subprocesses,
    and `context/refresh.md` is read raw rather than rendered as skill content.
    An env-var-with-fallback expression there would have silently resolved to the
    unqualified `~/.claude/plugins/data/claude-ops` guess, read no marker, and
    skipped the staleness check without saying so. `SKILL.md` now carries the
    substituted `data_dir=` assignment and `context/refresh.md` points at it.
  - A lane name is now validated as a single path component at config preflight
    (exit `3` on `/`, `\`, `.`, or `..`). The name is the marker's filename, so
    without that check two distinct configured lanes, `work` and
    `group/../work`, would share one marker file and a targeted restart of
    either would make the other's probe read a launch commit it never launched
    at. Rejecting rather than encoding keeps the documented
    `<data-dir>/lanes/<lane>-launch-commit` path literally true.
  - The marker path is namespaced by repo
    (`<data-dir>/lanes/<repo-key>/<lane>-launch-commit`). The data directory is
    plugin-wide but a lane name is only unique within one repo, so a
    conventional `work` lane in two checkouts would otherwise share a marker and
    each repo's probe would diff against the other's unrelated history, usually
    an invalid-revision error, at best a silently wrong answer. `<repo-key>` is
    `git hash-object` over `git rev-parse --show-toplevel`: a digest rather than
    a character fold, because folding collapses two real checkout paths like
    `/repos/foo-bar` and `/repos/foo/bar` onto one key, and git's canonical
    (symlink-resolved) toplevel rather than the `--repo` argument, because the
    documented probe asks git directly and both sides must land on the same key.
    Print the key for a checkout with
    `printf '%s' "$(git rev-parse --show-toplevel)" | git hash-object --stdin`.
  - A (re)start that cannot record its own commit (unresolvable HEAD, or a failed
    write) now removes any marker the previous launch left. Leaving it made the
    probe treat that older commit as the new session's launch point and report
    already-consumed merges indefinitely; removing it degrades the probe to its
    honest "no marker → skip" branch. `--dry-run` still touches nothing.

## [0.20.0]

### Added

- **`lanes`: per-lane `settings` passthrough, wiring the autonomy lane-stop gate into the shipped
  launch flow (#535 review follow-up).** The autonomy plugin's `Stop`-hook lane-stop gate is
  default-OFF and documents a per-session opt-in via `claude --settings`, but the lane launcher,
  the repository's shipped standing-lane flow, built only `claude --bg -n … [--model] [--effort]`
  and never supplied that override, so no launched lane ever received the gate or its operator
  notification. The lane config now takes an optional per-lane `settings` JSON object that the
  launcher passes verbatim as `--settings` (session-only, never persisted) on `start`/`restart`,
  validated as an object at preflight so a malformed value skips the lane instead of failing the
  launch with an opaque CLI error. Generic by design: any session-only settings override rides the
  same field; the gate opt-in (`pluginConfigs` → `autonomy@<marketplace>` → `options`) is the
  motivating example documented in `context/config.md`.

## [0.19.3]

### Fixed

- **`plugins` skill: `fleet-state.sh` no longer crashes with `Argument list too long` against a
  large-catalog marketplace (`#1336`).** Every `jq --argjson <name> "$value"` call site carrying a
  catalog/installed/enabled-scale JSON payload embedded that value as a literal command-line
  argument; for a marketplace catalog large enough (confirmed against a real 273-plugin catalog,
  reproduced here with a synthetic 500-plugin fixture), the serialized JSON exceeded the
  platform/shell's argv-length ceiling and `jq` failed before emitting anything, silently dropping
  that marketplace from `sync`/`audit`/`converge`. Confirmed on Windows Git Bash/MSYS `jq`, but the
  underlying argv-length ceiling is a real limit on every platform, just reached sooner there.
  Every affected call site now routes its payload through a temp file via `jq --slurpfile` instead
  of `--argjson`, so catalog size never determines whether a marketplace can be synced. Only the
  fixed-size boolean `--argjson` uses (`au`/`ci`/`autoUpdate`) remain untouched. Covered by a new
  large-catalog case in `fleet-state.test.sh` (asserts no argv-length crash and full,
  non-truncated output) plus a static guard locking the remaining `--argjson` count to booleans
  only.
  - Temp files created for `--slurpfile` routing live in one per-run directory removed by an EXIT
    trap; each call site invokes the writer inside a `$(...)` subshell, so files are not tracked in
    an array (a subshell-local append would vanish on return). The whole directory is the cleanup
    unit instead.
  - A malformed source file (e.g. `settings.json`) used to make the affected `--argjson` fail loud
    immediately; `--slurpfile` instead tolerates a genuinely empty payload as "zero JSON values"
    and would have silently degraded the report to `null` fields. The writer now emits a
    deliberately-invalid token for an empty payload so jq's own parser still errors at the call
    site, preserving the prior fail-loud behavior. Covered by a new malformed-`user_settings.json`
    case in `fleet-state.test.sh`.

## [0.19.2]

### Documentation

- `hooks/claude-ops-test-helpers.sh` now points at
  `docs/conventions/shell-test-helpers/README.md`, the repo's owner doc recording that per-plugin
  shell assert-helper duplication and per-script exit-code taxonomies are deliberate, not drift. No
  behavior change.

## [0.19.1]

### Fixed

- **`plugins` skill: the default (no-`--marketplace`) path no longer breaks after a mid-session
  version bump of claude-ops itself (`#1176`, audit finding F1).** `fleet-state.sh`'s
  `resolve_default_marketplace` exact-matched the running plugin root against the version-pinned
  `installPath` in `installed_plugins.json`; any time the session's loaded version differed from the
  installed one, whether from a marketplace `autoUpdate` shortly after session start or `sync`'s own
  Step-3 self-update, the join found nothing and the skill's primary invocation form failed with "could not
  resolve the default marketplace". Added a version-agnostic fallback that matches the version-stripped
  `…/cache/<marketplace>/<plugin>` prefix (exact match still tried first; marketplace stays
  distinguishable), plus a clearer error that prints the searched root and names the version-skew cause.
  Covered by a new version-skew case in `fleet-state.test.sh`.

### Changed

- **`context/gotchas.md`: generalized the CRLF gotcha (audit finding F2).** The trailing-`\r` hazard
  is not `jq`-only: any captured Windows value (`python` `print`, PowerShell interop, `git config`,
  a CRLF file read) can corrupt a constructed `claude plugin` id so the CLI reports
  `Plugin "<name>" not found` with the full id passed (marketplace suffix silently corrupted). Rescoped
  the entry to "any captured value", documented the collision with the bare-name symptom, and
  cross-referenced the two.
- **`plugins` SKILL.md: corrected the `install_new` render contract (audit finding F3).** An unset
  `${user_config.install_new}` renders the literal placeholder (the manifest `default` is not
  substituted for an unset key; verified against CC 2.1.218), the common default-config case. The doc
  now reads that literal placeholder as the expected unset state → use the default `ask` without
  flagging it as an invalid value; only an explicitly-set unsupported value is the invalid case.

## [0.19.0]

### Added

- **`skill_usage_scope` userConfig: the skill-usage store's home is now scope-selectable
  (`repo` | `user` | `data-dir`), and the repo scope keeps `git status` clean via a
  machine-local `.git/info/exclude` entry (`#1151`).** Previously the store was forced into
  every consuming repo's tree (`.claude/observability/skill-usage.jsonl` as untracked
  `git status` noise) and the `skill_usage_dir` containment validation made user/machine
  scope unreachable by config, containment as a ceiling instead of a default. Now: `repo`
  (default, unchanged location) resolves the contained `skill_usage_dir` subpath under the
  repo root and idempotently adds the store dir to `.git/info/exclude` (machine-local; never
  `.gitignore` or tracked files; tracked content is unaffected by ignore semantics; opt out
  with the new `skill_usage_git_exclude=false` for teams that deliberately commit the
  telemetry); `user` resolves the same contained subpath under `$HOME`, one cross-repo
  operator store; `data-dir` writes `${CLAUDE_PLUGIN_DATA}/skill-usage/<repo-slug>`,
  plugin-owned, update-safe, keyed by repo. Unknown scope values fall back to `repo` with a
  one-time advisory (prose-validated; the manifest schema has no enum type). Store rows gain
  `project` (project-root basename, display) and `project_id` (basename + 8-char digest of
  the physical path, keeping same-basename checkouts distinguishable) so cross-repo scopes
  keep repo identity; the data-dir key uses the same collision-resistant slug, and the
  exclude line is segment-normalized (a configured `./x` or `x//y` still matches) and
  glob-escaped (`*` `?` `[` in a configured dir write a literal exclude pattern, not a
  glob that over-matches sibling dirs). A `skill_usage_dir=.` (repo-root) store excludes
  the store file (`/skill-usage.jsonl`) rather than the whole tree.
  **Default-flip decision (recorded):** the default deliberately stays `repo`: the store
  sits beside `hook-events.jsonl` per the observability skill's project-local posture (that
  skill reads only `hook-events.jsonl` and the OTEL store, so colocation is convention, not
  a read dependency), the exclude entry removes the status noise that motivated the change,
  and flipping would silently relocate existing consumers' data.

## [0.18.3]

### Security

- **`plugins` fleet-state: hook-utils.sh is now resolved only from the script's
  own location, closing an arbitrary-file `source` via `FLEET_STATE_HOOK_UTILS`.**
  The test-only `FLEET_STATE_HOOK_UTILS` env override let any caller able to set
  an environment variable (a project `.claude/settings.json` env block, an
  inherited shell, another hook) redirect the `source` at an attacker-controlled
  file, executed with the script's ambient permissions. The existing guard only
  checked the path existed, not that it was trusted. `hook-utils.sh` is a fixed
  sibling shipped with the plugin, so it is now loaded unconditionally from the
  script-relative plugin root; the override was removed rather than gated because,
  once the path is script-relative, an override can only ever equal that trusted
  default (both test call sites already resolved to it). `CLAUDE_PLUGIN_ROOT` is
  no longer consulted for this sibling file (it equals the script-relative root
  in production); it is still used for marketplace self-resolution. The
  script-relative path is computed with `builtin cd`/`builtin pwd` and
  `command dirname` so an inherited environment that exports shell functions of
  those names (`BASH_FUNC_cd%%` and friends, imported by bash before the script
  runs) cannot hijack the computation and redirect `source` at an attacker tree.
  No behavior change in production.

## [0.18.2]

### Changed

- Sync of the shared `hook-utils.sh`: the git-option parser distinguishes `--config-env`
  (an env-var name) from `-c`/`--config` (an inline value), and a `--config-env` alias for
  a guarded subcommand is refused by shape rather than by resolving the environment
  variable's value (`#740`). No behavior change for this plugin: it does not inspect git
  config values; shipped so consumers receive the shared library update.

## [0.18.1]

### Changed

- **`lanes` skill: document that a relaunch is the only context reset a loop
  lane gets.** A `/loop` lane re-invokes in the same session and cannot `/clear`
  itself, so the "restart at ~N% context" discipline has no in-session
  enforcement; the skill's `restart` (fresh session from the canonical prompt) is
  the actual reset, and it is operator- or launcher-initiated, not automatic. The
  SKILL.md now states this so a lane prompt does not wrongly assume per-cycle
  freshness. Interim documentation ahead of an automatic relaunch trigger. (#551)

## [0.18.0]

### Added

- **`statusMessage` declared on every hook's `hooks.json` handler** (8 handlers)
  (hook-observability convention, `docs/conventions/hook-observability/`).

### Fixed

- **`skill-usage-audit` and `skill-usage-expansion-audit`'s config-invalid /
  destination-unwritable skip paths are now user-visible.** Previously
  agent-only (`additionalContext`), matching neither channel a missing
  runtime prerequisite requires per the doctrine. Both now route through
  `hook::emit_skip_notice` gated by `hook::notice_once` (once-per-session
  `systemMessage` + `additionalContext`).

## [0.17.4]

### Fixed

- **`morning-brief` test coverage gaps and `usage()` fragility.** Three non-blocking
  nits deferred from the PR #569 review: added a regression test for the
  `any=0` telemetry path (a non-empty comments array where none carry a `lane:`
  field), added a regression test for `--rec-maxlen 0` (full, untruncated
  RECOMMENDED preview), and replaced `usage()`'s hardcoded `sed -n '2,35p'` line
  range with a sentinel-based extraction (shebang to first blank line) so the
  header comment can grow or shrink without silently truncating or over-running
  `--help` output.

## [0.17.3]

### Changed

- **lanes: recorded why the mid-session staleness git probe is not `!`-injected.**
  Evaluated the lanes skill's git probes against the precompute convention (#864).
  The two `git rev-parse --show-toplevel` probes in `SKILL.md`'s front matter are
  already `!` dynamic-context injections (fallback + `shell: bash`), so nothing to
  convert there. The `context/refresh.md` staleness probe correctly stays a body
  instruction. It fails all four conditions: conditional (only when weighing a
  restart), needs a computed `<lane-launch-commit>` argument, and its `git fetch`
  is an unbounded network round-trip that mutates remote-tracking refs. Added that
  reason inline so a future reader does not re-litigate the decision.

## [0.17.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention: bash-only pipelines must not fall through to a
  PowerShell host.

## [0.17.1]

### Fixed

- **`install_new` userConfig had no `default` key.** SKILL.md's `plugins` skill renders
  `${user_config.install_new}` expecting Claude Code to substitute the configured value, falling
  back to `"ask"` when unset; with no declared default, the literal placeholder leaked through
  unrendered instead. Added `"default": "ask"` to the `install_new` entry in `plugin.json`,
  matching what the entry's own description already documented and the pattern every boolean
  option in the manifest already follows (e.g. `api_error_audit_enabled`).

## [0.17.0]

### Added

- **`lanes` skill: scripted two per-cycle lane mechanics that need no reasoning.**
  A `/loop` lane otherwise hand-assembles both every session; now the prompt
  references a script and the output is deterministic and testable.
  - **`machine-behavior.sh`** emits the MACHINE-BEHAVIOR block as a verbatim-printable
    text block: gh identity, clone path, worktree inventory (root + count +
    per-worktree branch), and installed plugin versions. It emits only
    mechanically unambiguous facts: it deliberately does NOT compute "deviations
    from standing rules" (a model judgment over prose rules, not a scripted field).
    Plugin versions are the INSTALLED runtime versions (read from
    `installed_plugins.json`), which can lag repo HEAD mid-session per
    `context/refresh.md`, the honest number for a running lane. `--plugin <id>`
    (repeatable) scopes the block to the plugins a lane runs.
  - **`telemetry-upsert.sh`** maintains exactly ONE marker-identified telemetry
    comment on a tracking issue, editing it in place instead of posting a second
    (the interim home of the #502 telemetry contract). It writes a
    machine-detectable sentinel `<!-- claude-ops:lane-telemetry marker=STR -->`,
    finds it across all comments (paginated, so a match on any page prevents a
    duplicate) and PATCHes it; failing that, adopts the most recent comment by the
    authenticated user carrying the raw marker as a whole token (boundary-matched,
    so a shorter marker never adopts a longer lane's comment); else creates one. The marker
    charset excludes `>` so it can never close the HTML comment early. Because the
    script is prompt-driven, inputs are hardened against exfiltration: `--repo` is
    validated as `owner/repo` before URL interpolation, a real `--body-file` must
    resolve under `--body-dir`/`$CLAUDE_PLUGIN_DATA` and may not be a symlink
    (pipe an in-memory body via `-`), and the body is capped at 64 KiB.

  Both ship with a sibling `.test.sh` (PATH-stubbed `gh`/`git`, fixture
  `installed_plugins.json` and comment lists, no network) and are documented in
  the skill's `SKILL.md`. (#538)

## [0.16.0]

### Added

- **`plugins` skill: `fleet-state.sh` now emits `missing_from_user_install`.**
  A new user-scope completeness field (catalog ids not installed at `user`
  scope, minus any explicitly opted out) alongside the existing all-scope
  `missing_from_install`. `sync` Step 4 now keys its user-scope install offer
  off this field: a plugin installed only at `project`/`local` scope was absent
  from all-scope `missing_from_install` and so was never offered a user-scope
  install, silently breaking the "usable from any directory" guarantee for it.
  The existing `missing_from_install` field and its all-scope semantics are
  unchanged; the report template (`SKILL.md`) references the new field for its
  "needs install" action. (#254)

### Fixed

- **`plugins` skill: `fleet-state.sh` shape validation now checks each plugin
  entry, not just the top-level type.** A drifted individual entry (a non-array
  value) passed the `{plugins: {...}}` object check, then failed inside the
  installed-flatten `jq` pipeline in a command substitution; with `set -uo
  pipefail` but no `set -e` the failure was swallowed and the script exited 0
  with `installed: []` instead of failing loud per its stated design. The check
  now asserts every entry is an array and exits 2 on drift. (#254)
- **`plugins` skill: `fleet-state.sh --marketplace` with no name now exits 2
  instead of infinite-looping.** With one positional param left, `shift 2`
  failed silently (no `set -e`), leaving `$1` unchanged so the arg loop re-read
  `--marketplace` forever and the post-loop guard was never reached. The empty
  check now runs inside the `--marketplace` branch, before `shift`. (#254)

## [0.15.4]

### Changed

- **`changelog` skill: installed CC version is now precomputed via `!`
  dynamic-context injection.** The version-awareness step previously told Claude
  to run `claude --version` as a body instruction (a per-invocation tool
  round-trip); it now inlines the probe at load time with
  `` !`claude --version || echo "(CC version unavailable)"` ``. The probe is
  deterministic and read-only, carries the mandated `|| echo` defensive
  fallback, and drops the bash-only `2>/dev/null` redirect so the command and
  its fallback stay valid on both the bash default and the Windows PowerShell
  host. No behavior change.

## [0.15.3]

### Added

- **`lanes` skill: mid-session staleness & restart-cadence guidance
  (`context/refresh.md`).** Loop lanes merge fixes to the very plugins they run on,
  but a running lane keeps the skill versions it loaded at launch. New
  documentation establishes, against current Claude Code docs, that a true
  mid-session hot-reload of a running loop lane is not achievable, since a live session
  retains its launch-time plugin versions, `/loop` never re-reads a skill's body on
  later cycles, and a loop cannot self-trigger `/reload-plugins`, so restart is the
  honest refresh mechanism (composing with the #496 context-reset cadence). Adds a
  read-only git probe to detect an unconsumed self-fix on `origin/main` and a
  trigger-based + periodic-floor restart cadence keyed to `/claude-ops:lanes
  restart`. The probe resolves the repo's default branch rather than assuming
  `main`. SKILL.md gains a summary section, a cross-reference, and an eval. No
  script or behavior change. (#514)

## [0.15.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.15.1]

### Fixed

- **`lanes` skill: launch aborts on a failed pre-launch refresh.** `start` /
  `restart` previously ran `refresh_repo_and_plugins || rc=1` and launched lanes
  regardless, so a failed `git pull --ff-only` (divergent/dirty checkout) or
  `claude plugin marketplace update` still seeded background lanes from stale
  repo/plugin state. The refresh is a documented launch prerequisite, so an
  unexpected failure now hard-stops the launch (exit non-zero) with an actionable
  message; `--no-pull` / `--no-update` remain the intentional-skip path (a
  skipped step is not a failure). (#639)

- **`lanes` skill: unknown restart/stop targets are rejected before any refresh
  mutation.** `restart does-not-exist` ran `git pull --ff-only` +
  `claude plugin marketplace update` before discovering the target was unknown.
  The `TARGET_LANES` existence check now runs up front in `main`, ahead of the
  refresh step, so a misspelled target fails fast (exit 3) with no repo/plugin
  mutation, matching `stop`'s fail-first behavior. (#639)

## [0.15.0]

### Added

- **`lanes` skill**: a scripted launcher that starts, restarts, stops, and
  reports loop lanes as **named background Claude Code sessions** seeded from
  canonical prompt files, replacing the manual morning refresh (cancel loop,
  clear, re-paste the canonical prompt) across N lanes. `start` (default) and
  `restart` first `git pull --ff-only` and `claude plugin marketplace update`,
  then launch each configured lane with `claude --bg -n <lane>` mirroring the
  lane's `model`/`effort`; `status` prints a per-lane running/stopped table with
  the live sessionId; `stop` ends a lane via `claude stop <sessionId>` (resolved
  from `claude agents --json`, since there is no `claude agents stop` verb). Acts on a
  session **only** when its name is a configured lane, so a hand-started session
  is never touched. Lanes come from a JSON config (`--config`, else
  `$CLAUDE_OPS_LANES_CONFIG`, else `<repo>/.work/lanes.json`); `--dry-run`,
  `--no-pull`, `--no-update`, and `--agents-json` support previewing and offline
  reuse. Prompt files are read from a session-local `.work` dir today via the
  single `prompt_dir`/`resolve_prompt_dir` interface, which composes with #480
  (loop-prompt authoring skill) when durable prompt storage lands.

## [0.14.0]

### Added

- **`morning-brief` skill**: a read-only, `gh`-based operator morning view for
  the current repo, collapsing the daily hand-run queries into one 5-second
  picture: open counts per queue label (`priority: needs-triage`, `status: ready`,
  `status: needs-decision`, `needs-human`), the gh-native merge-ready PR list
  (non-draft + `mergeStateStatus=CLEAN`), parked `status: needs-decision` issues
  with their RECOMMENDED lines (uppercase marker preferred, case-insensitive
  fallback), and loop-lane telemetry freshness (per-lane `last-cycle` age, marked
  `STALE` past `--stale-hours`, plus any `flags:`). Owner/repo is derived from
  `gh repo view`, never hardcoded; the telemetry issue is auto-discovered by title
  (`--telemetry-issue` to pin) and degrades to "no telemetry issue found" where
  absent. The authoritative PR merge gate remains `/source-control:babysit-prs`;
  this list is a fast glance, not a substitute for that skill's classification.

## [0.13.1]

### Changed

- **`hook-telemetry-sink` quiet jq skip documented at the site** with a
  `silent-skip-ok` annotation (the marketplace's new silent-skip CI gate). No
  behavior change: the sink is fire-and-forget, since its producer discards
  stdout+stderr, so prerequisite visibility is owned by the producer side.

## [0.13.0]

### Changed

- **BREAKING: `known-issues scan` is read-only on bare invocation** (fleet
  conformance wave: the naming doctrine's `scan` verb contract). It reports
  untracked references and prints the registering invocation; the registry
  write now requires the explicit `scan --add` override.

## [0.12.0]

### Changed

- **`setup` skill refactored onto the uniform check/apply contract** (fleet conformance wave).
  `/claude-ops:setup` replaces the interactive-validation shape with `check` (default, read-only:
  reports the effective `registry_dir` and `skill_usage_dir` destinations, their defaults, and
  containment status as PASS/FAIL/INFO) and `apply` (non-interactive: states the
  per-machine-vs-repository-resident tradeoff and routes reconfiguration through Claude Code's native
  prompt, with the fresh-install-only `--config` headless semantics). Containment validation, the
  personal-not-team-policy framing, and the dated `pluginConfigs` claim are unchanged. Setup still
  never writes user settings or `pluginConfigs`.

## [0.11.3]

### Changed

- **Freshness riders on platform-fact docs** (fleet conformance wave). The
  `plugins` skill's scope-semantics doc now carries a verified-date header
  (all version-gated claims re-verified: `/reload-plugins --force` ≥ 2.1.163,
  renames ≥ 2.1.193, `plugin prune` ≥ 2.1.121, `userConfig` type set); the
  monitor-restart claim now cites its actual source (plugins-reference). The
  setup skill's `pluginConfigs` claim is dated and pinned to ≥ 2.1.207.

## [0.11.2]

### Changed

- Refresh of the bundled shared hook-utils library, which gains the git argv-grammar parser used by
  the guardrails plugin's git guards. No behavioral change to this plugin's hooks.

## [0.11.1]

### Changed

- Shared `hook-utils.sh` resynced with the fleet's new prerequisite-visibility
  helpers (jq-free notice emitters, once-per-session gate, jq gate). No
  behavior change for this plugin's audit hooks. README now states the hook
  runtime (Bash via Git Bash on native Windows, jq) and the jq fail-open
  behavior.

## [0.11.0]

### Changed

- **Per-hook kill switches migrated to native `userConfig`** (the fleet-wide
  kill-switch doctrine ruling). Each audit hook's toggle is now a `userConfig`
  boolean (default `true`), read by the hooks through the native
  `CLAUDE_PLUGIN_OPTION_<KEY>` hook-process mirror: `api_error_audit_enabled`,
  `config_change_audit_enabled`, `instructions_loaded_audit_enabled`,
  `permission_denied_audit_enabled`, `pre_compact_audit_enabled`,
  `skill_usage_audit_enabled` (shared by both skill-usage audit hooks), and
  `tool_failure_audit_enabled`. The `instructions-loaded-audit` session_start
  opt-in is now the `instructions_loaded_audit_log_session_start` option
  (default `false`), and the stdin read bound is the `stdin_read_timeout` option
  (default `2`). Configure interactively with `/plugin configure claude-ops` or
  headless via `claude plugin install --config KEY=VALUE`.
- **BREAKING:** the `HOOK_<NAME>_ENABLED` and
  `HOOK_INSTRUCTIONS_LOADED_AUDIT_LOG_SESSION_START` environment variables are
  retired and no longer read. A consumer that set any of these in a settings
  `env` block must re-express the value as the matching `userConfig` option.
  Zero-config behavior is unchanged (all audit hooks on, same defaults). The
  `HOOK_TELEMETRY_SINK` consumer-side telemetry integration point is unaffected.

## [0.10.1]

### Changed

- References to the renamed `/planning:plan` skill (was `/planning:architect`, planning 0.13.0 breaking rename) retargeted. Version bumped so existing installs receive the rewritten prompts.

## [0.10.0]

### Changed

- **Breaking:** renamed the `troubleshoot` skill to `known-issues` (plugin ID `claude-ops` is
  unchanged). Update any old invocations: `/claude-ops:troubleshoot` → `/claude-ops:known-issues`.
  The skill looks up and tracks known upstream Claude product issues; it never diagnoses or fixes
  local problems, so the old name over-promised. Behavior, actions, and the `registry_dir` option
  are unchanged; the registry is now referred to as the known-issues registry.

## [0.9.0]

### Added

- New `plugins` skill (`/claude-ops:plugins`): brings a machine's plugin fleet current on demand.
  `sync` (default) refreshes marketplaces, updates in-repo project/local-scope installs plus the
  user-scope sweep, installs new catalog plugins per the `install_new` policy, and fills any
  `enabledPlugins` completeness gap, all CLI-mediated, never hand-editing Claude Code's internal
  state files. `audit` runs the same algorithm read-only. `converge` is the one action that can
  touch a committed `.claude/settings.json`: it detects actionable (version-behind) scope
  divergence, previews and confirms per plugin, then surfaces the resulting diff for review, never
  auto-committed, and it aborts outright in an autonomous session. Adds a read-only
  `scripts/fleet-state.sh` state-inspection script and the `install_new` userConfig scalar
  (`ask` default / `all` / `none`).

## [0.8.0]

### Changed

- Rewired OTEL retention to stop, poll, and start the provisioning-owned `otelcol-contrib`
  Windows service. A failed stop or status query aborts before mutation; the prune lock remains
  held through restart, and a failed restart is visible to the caller.

### Removed

- Removed the duplicate Collector configuration and the private/public `start-collector.sh`
  process launchers. Machine provisioning is now the sole Collector lifecycle and configuration
  owner.

## [0.7.0]

### Changed

- Moved long-running telemetry lifecycle to machine provisioning: the boot-time
  `otelcol-contrib` Windows service owns collection, and the provisioning Compose stack owns the
  optional Aspire dashboards.

### Removed

- Removed the private and public `start-dashboard.sh` entry points and their tests. Claude
  sessions no longer create or replace machine-owned dashboard containers.

## [0.6.0]

### Changed

- Renamed three skills (plugin ID `claude-ops` is unchanged, only the leaf names moved). Update any
  old invocations:
  - `claude-observability` → `observability` (`/claude-ops:observability`)
  - `claude-troubleshooting` → `troubleshoot` (`/claude-ops:troubleshoot`)
  - `claude-code-changelog` → `changelog` (`/claude-ops:changelog`)
