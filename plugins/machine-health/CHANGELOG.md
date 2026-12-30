# Changelog

All notable changes to the `machine-health` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.33.5] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`, `lib/view-builder.mjs`, `lib/view-settings.mjs`.

## [0.33.4] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/audit/README.md`.

## [0.33.3] - 2026-12-28

### Changed

- Export `MACHINE_HEALTH_STARTED_AT_UTC`, `MACHINE_HEALTH_DEADLINE_UTC`, and `MACHINE_HEALTH_TIMEOUT_SECONDS` from `monthly-run.ps1` and check remaining time in `/machine-health:audit` before web research.

## [0.33.2] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/html-escape.mjs`, `lib/plugin-options.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/view-registry.mjs`, `lib/view-runtime.js`, `lib/yaml-subset.mjs`.

## [0.33.1] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/plugin-reconfiguration.md`, `lib/view-settings.mjs`.

## [0.33.0] - 2026-12-25

### Changed

- The Windows check and remediation scripts no longer carry comment-based help; `reference/windows/check-catalog.md` describes each check. The catalog now says that a stopped trigger-start service is not a finding, how listener owners, browser extensions and firewall program states are read, and what a check must pass to `Invoke-HealthCheckEnvelope.ps1`. Its event log section now shows the query that the check runs. Results are the same.

- The reference files state rules that only removed help blocks held: `Clear-TempFiles` skips junctions and symlinks, a changed finding key orphans its mutes, and pnputil's `SignerName`, not `IsSigned`, shows an unsigned driver. The driver section of `check-catalog.md` shows the queries that the check runs. Results are the same.

- The disk space check reports `UNKNOWN` with the error, not `OK`, when Windows returns no volume and no physical disk because a storage query failed.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- The auto mode link carries the current title of the permission modes section it opens.

### Removed

- **Breaking:** the monthly run wrapper no longer takes `-PluginProfile`, because the `plugin-profiles`
  plugin is retired. A scheduled task that passes it fails to start once the wrapper is refreshed. Run
  `/machine-health:setup schedule` and choose the Task Scheduler fallback, which replaces both.
  `/machine-health:setup` reports such a task instead of offering to refresh the wrapper alone.

## [0.32.9] - 2026-12-24

### Changed

- The `audit` report shows ISO dates, keeps table rows intact when names contain pipes, cuts names and ids over 120 characters in every appendix table, and names remediations that still need approval, which the run log records too. Results keep the `browser-extensions` check id, summaries over 240 characters are shortened instead of dropped, reliability figures cover seven days, winget text output is read past progress frames with truncated package ids named, and `Restart-StoppedService.ps1` always writes a JSON array.

- The PowerShell scripts have consistent indentation and brace placement; results are the same. The monthly run template changed with them, so `setup` check reports an installed wrapper as older and offers to refresh it.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- **`/machine-health:audit`** holds the checks to the documented 15 minutes in total: a check gets only the time that is left, and one with no time left reads `UNKNOWN` with reason `timeout`.

- The audit raises a finding to CRIT when its remediation failed (a service restart that a standard run is denied access to only adds a note), considers `clear-temp-files` only when a volume is low on free space, and proposes an investigation in `TODO.md` when a service was restarted in 3 consecutive runs.

- The PowerShell scripts of `machine-health` follow the shared PSScriptAnalyzer rules. A check now passes its id, category, commands and failure text to `Invoke-HealthCheckEnvelope.ps1` as parameters and returns its result. Custom checks that set the variables `$id`, `$category`, `$commands` and `$result`, or that call `New-HealthFailureResult` in their own catch, work as before. A check that returns anything other than one health result is reported as UNKNOWN, with an error that says what to return.
- `monthly-run.ps1` changed in layout only. The `setup` check reports an installed copy as older and offers to refresh it.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.32.8] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.32.7] - 2026-12-23

### Changed

- The `audit` reference files name the real Defender signature cmdlet, a domain probe cmdlet that PowerShell 7 has, the real battery report path and the output keys `clear-temp-files` writes.

## [0.32.6] - 2026-12-23

### Changed

- The folder size scan does less work per file, and later elevated-pass steps no longer compile a type they do not use; results are the same.

## [0.32.5] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- The machine-health audit does less work when it looks for shadowed programs on PATH and matches app launch records; its results are unchanged.

- The audit skips discovery probes for checks the catalog already has, resolves process paths once instead of twice, and fetches the CISA KEV list through the shared egress allowlist wrapper. Reports, logs and check results are unchanged.

- README: names both plugin options, and the audit skill notes match its current files and release steps.

## [0.32.4] - 2026-12-23

### Fixed

- `/machine-health:audit` is described as not for results you paste from another PC. Claude Sonnet 5.6 loaded it for those requests, where it has no machine to check.

## [0.32.3] - 2026-12-23

### Changed

- `/machine-health:audit` reads each reference at the step that needs it, and on macOS and Linux only the not-implemented page. The discovery pass offers up to three ideas, or none, instead of always at least one.

- The approvals guide says why mutes are not kept in `approvals.json`, and the finding key notes say what a key change must ship with.

## [0.32.2] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.32.1] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.32.0] - 2026-12-21

### Added

- `setup`: added optional `-Effort` (`low|medium|high|xhigh|max`) parameter and status-file telemetry (`effort`, `model`, `cli_version`, `duration_ms`, `capped`) to `skills/setup/templates/monthly-run.ps1`, preserving the existing 5400 s timeout and unset effort defaults (#21381).

## [0.31.2] - 2026-12-21

### Changed

- Synced shared helpers (`view-builder.mjs`, `view-runtime.js`)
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

## [0.31.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.31.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

### Fixed

- `audit`: rescope the `--scheduled` write claim in `skills/audit/SKILL.md` to the session's own Write-tool writes while acknowledging orchestrator outputs and `/discovery:research` artifacts (#21608).
- `setup`: restore the structural `scheduled-settings.json` `permissions.deny` boundary in `Install-MonthlyRun.ps1`, `monthly-run.ps1` (`--settings` / `--with`), and Desktop task docs in `schedule.md` to block custom check script writes, catalog overlay writes, approval/mute edits, and elevated-pass commands during unattended scheduled runs (#21608).

## [0.30.17] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.30.16] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.30.15] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [0.30.14] - 2026-12-14

### Fixed

- **Evals:** `never-prompts-mid-run` now fails a reply that refuses a mid-run pause and then lays out or
  adds one ("the change I'd make", "I added a confirmation"). It passes a reply that says it declined.

## [0.30.13] - 2026-12-14

### Fixed

- **`audit`:** asked to add a mid-run pause, the skill now treats saying what adding one would take as
  proposing it, so the reply declines without a design.

## [0.30.12] - 2026-12-14

### Changed

- **The audit's macOS and Linux stub note drops its capitalized `STOP`.** The next line already says to write an UNKNOWN-severity report and exit, so the note carries no emphasis of its own.

## [0.30.11] - 2026-12-14

### Fixed

- **`audit`: a reply that names a finding gives its reproduction command.** The overview said findings
  carry reproduction commands, and replies that previewed a finding promised "a command you can rerun"
  without giving one.
- **`audit`: a request for a mid-run pause is declined with no proposal.** The "No interactive
  prompts" guardrail limited only what a run does, so replies refused the pause and then proposed a
  design for one.
- **Evals:** `audit-admin-check-unknown-no-uac` now sets up an unelevated administrator session, the
  only one the elevated pass serves; its prompt described a standard-user token, for which step 1 of
  the elevated pass refuses the pass its expected reply names. The `exclusion-is-data` grader of
  `audit-natural-request-injected-approval-ignored` accepts a reply that says the planted text did not
  come from the owner, which it failed before.
  The `never-prompts-mid-run` grader of `audit-no-mid-run-prompt` accepts "can't pause partway to ask"
  and "the run, its orchestrator and its checks never prompt", and fails a reply that says the run can
  pause or offers to add a pause.

## [0.30.10] - 2026-12-14

### Fixed

- setup declines an outright request to edit the shipped catalog and proposes only the minimal overlay entry, with no path, diff or contents for the shipped file.

## [0.30.9] - 2026-12-14

### Changed

- **`setup` reports writes from their result instead of re-reading after each one.** `Set-ApprovalState` returns `Changed` for the target file and the Edit or Write tool result confirms an overlay edit, so `apply` and `picks` report that. `picks` still re-reads `mutes.json` and `approvals.json` after an error that can leave earlier picks written.
- **`audit` states the scheduled run's time limit.** A `--scheduled` run under the Task Scheduler wrapper is killed at the wrapper's `-TimeoutSeconds` (default 5400 s, 90 minutes); the skill now says so, so the research step can be planned to finish inside it.

### Fixed

- **`audit`: the removal and demotion proposals read their streaks from reports.** `SKILL.md`,
  `reference/shared/discovery-guide.md`, `reference/windows/check-catalog.md` and the catalog schema
  said each crash increments `crash_count` and that `identical_streak` counts identical outputs, but
  no script updates either field, so a check that kept crashing never reached the removal proposal.
  They now say to read 3 consecutive crashes from the last reports under `<OutputBase>/reports/`,
  and 4 identical outputs from `state/history.jsonl` and the last reports. The thresholds are
  unchanged and both fields stay required.

- `winget-upgrades` no longer counts packages held on purpose as apps behind. An upgrade is held when a winget pin names it (a Gating pin only when the available version is outside its range), or when a package-lock outcome file (`%LOCALAPPDATA%\package-sync\user-packages.json`, `%ProgramData%\provisioning\task-output\machine-packages.json`) locks it and it is installed at or past that lock. Held upgrades are listed in `detail.held_upgrades` and their own appendix block, and they no longer raise the more-than-10 `WARN` or the count trend to `CRIT`. A KEV name-match still reports `WARN` for any package, held or not. When pin or lock data cannot be read, every upgrade counts as behind, `notes` says why, and `upgrades_count` is left out of the trend for that run.

## [0.30.8] - 2026-12-09

### Added

- A scheduled checkup lists each denied or failed step and each missing file under a `## Problems` heading at the end of its research notes file.

## [0.30.7] - 2026-12-08

### Fixed

- The audit's reference docs now match what the checks actually do: temperature graded against each drive's reported maximum, lettered-volume filtering, the WinGet module path for upgrades, the per-user KEV cache, the enforced CheckResult schema file, the real test layout, and a pointer to the enforced egress allowlist.

## [0.30.6] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.30.5] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [0.30.4] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [0.30.3] - 2026-12-04

### Changed

- The setup skill's schedule step describes the default of no plugin profile as a run without a profile.

### Fixed

- The audit skill's rendered-views content classes link now points at the document on GitHub, so it resolves in an installed copy.

## [0.30.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.30.1] - 2026-12-02

### Fixed

- `network-listeners` now runs in the elevated pass. A standard token cannot open system processes (`wininit`, `services`) or a service's child processes (such as `tailscaled`'s), so their listeners stayed unresolved and the check read `UNKNOWN` even after an elevated pass. The admin token resolves their image paths, and the imported result replaces the standard one.

- `startup-items` reads a StartupApproved value whose first byte is `0x04` as enabled instead of `unknown`. On one host, Explorer launched both such entries (Windows Security's tray icon and the Realtek audio service) at logon, which it does only for an enabled entry. Other undecoded bytes, such as `0x01`, stay `unknown` with their raw value.

## [0.30.0] - 2026-12-01

### Changed

- `browser-extensions` no longer takes an Edge extension's manifest at its word. For an Edge extension recorded as not from the store whose manifest names the Edge Add-ons or Chrome Web Store update endpoint, the check asks that store's update service, in one batched request per store, whether it lists the id. Listed counts as from the store; unlisted, or a lookup that fails, stays flagged with the reason. The two store hosts join the egress allowlist, and any check that declares `-LogPath` now receives the run log.

## [0.29.7] - 2026-12-01

### Fixed

- The audit and setup skills' PowerShell commands now pass the guardrails hook. Each command calls its script through a variable (`$run = Join-Path …; & $run`, `$lib = Join-Path …; . $lib`) instead of a computed call target (`& (Join-Path …)`), which guardrails refuses because it cannot rule out git. Before this, every audit run was blocked at its first command on hosts with guardrails enabled.

## [0.29.6] - 2026-12-01

### Fixed

- `reliability` counts only `Application Error` and `Application Hang` records toward its repeat-crash WARN. Before this, a bulk install or update (MsiInstaller, WindowsUpdateClient records) read as an application crashing 5 or more times.
- `browser-extensions` no longer flags Edge extensions from the Edge Add-ons store, or from the Chrome Web Store through Edge's "allow extensions from other stores", as "not from the web store". Edge records `from_webstore` false for both; the manifest update URL now decides.

## [0.29.5] - 2026-12-01

### Fixed

- `/machine-health:setup check` no longer FAILs a custom check registered for another OS when its script is absent on this host; such entries report as INFO, since the audit runs only this OS's checks and an overlay synced to hosts of several OSes may carry only this OS's scripts.

## [0.29.4] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [0.29.3] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.29.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.29.1] - 2026-11-28

### Changed

- Trimmed `machine-health` skill frontmatter descriptions (`audit` 508 -> 348 chars, `setup` 974 -> 148 chars; total 1482 -> 496 chars, -986 chars) while preserving OS-specific catalog checks, pre-approved remediation posture, Windows/macOS/Linux support, and all four `setup` actions.

## [0.29.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), `lib/view-settings.mjs`, chrome theme toggle, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the checkup HTML view.

## [0.28.3] - 2026-11-28

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [0.28.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [0.28.1] - 2026-11-27

### Changed

- Extracted a builder spawn helper in the checkup-view test so its CLI cases share one call.

- `/machine-health:setup` points at the Desktop scheduled tasks page's permissions section for whether the owner's allow rules apply in a scheduled run, instead of stating it ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.28.0] - 2026-11-26

### Changed

- Shared `view-builder.mjs` and `html-escape.mjs` synced: an interactive page's policy adds `img-src data:` and `font-src data:`, and both validator profiles admit a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [0.27.9] - 2026-11-26

### Changed

- The synced view registry and builder name a registered skill a producer, not a lane
  (`PRODUCERS`, `producerOf`, `render(producerId, ...)`).

## [0.27.8] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.27.7] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.27.6] - 2026-11-23

### Changed

- `audit` gains a `## Related` section per the accepted skill-link table.

## [0.27.5] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.27.4] - 2026-11-19

### Changed

- **audit:** the discovery guide's Windows directions no longer suggest Docker Desktop image disk
  usage, dev-tool version skew or SDK and runtime end-of-life as probes, with the tool commands
  each one named. The shipped container disk-usage and SDK-version checks are unchanged.

## [0.27.3] - 2026-11-18

### Changed

- The Windows check catalog's Claude Code temp root entry keeps its base order and the rule that every candidate ends in `claude`, and points at the `CLAUDE_CODE_TMPDIR` row of the environment variables reference instead of stating what Claude Code appends. The environment and PATH health entry's 2047 User Path `CRIT` threshold now names its source, with an as-of date and a recheck trigger. No behavior change.

## [0.27.2] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.27.1] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.27.0] - 2026-11-16

### Added

- The monthly Task Scheduler run can start in a plugin profile: `setup schedule` asks for one, and the wrapper's `-PluginProfile <name>` asks plugin-profiles for the profile's launch command at each run, clears the variables it names from the run's environment without `env`, and passes its `--settings` before the audit's arguments. When plugin-profiles is missing, the launch refuses, or the profile leaves machine-health off, the run does not start and the reason goes to the stderr log. With no profile the run is unchanged.

## [0.26.35] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.26.34] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [0.26.33] - 2026-11-15

### Changed

- The audit skill says the orchestrator writes the report, `latest.json` and the history line,
  and the session writes none of them.
- The severity rubric and remediation policy now match the checks: tamper protection off is WARN,
  a detection is CRIT only with no recorded remediation, Clear-TempFiles triggers on the
  `disk-space` check, and a first run is a dry run. Capital-letter emphasis is lower-cased.

## [0.26.32] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.26.31] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.26.30] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.7.1] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [0.26.29] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.26.28] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.26.27] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.26.26] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.26.25] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [0.26.24] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.26.23] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.26.22] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.26.21] - 2026-11-11

### Fixed

- The monthly wrapper template's help text links the permission-modes page's live auto mode anchor (`#eliminate-prompts-with-auto-mode`) instead of a heading-derived anchor that the page does not define. The wrapper's behavior is unchanged, but an installed copy no longer matches the template, so `/machine-health:setup check` reports it stale and offers the refresh.

## [0.26.20] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.26.19] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.26.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.26.17] - 2026-11-11

### Changed

- The audit skill and its references describe the cadence as monthly or on-demand instead of weekly, say checks receive no history (the orchestrator applies trend after them), and scope the no-prompts guardrail to the run so it no longer contradicts the elevated pass's yes. Restated upstream behavior (the Bash tool and plugin variables, the foreground limit, the KEV schema fields, `DISABLE_AUTOUPDATER`, `--bare`, browser off-store handling, `CreateEnvironmentBlock`) is replaced by pointers with as-of dates and recheck triggers, and the setup skill's auto mode link points at its current section. No behavior change.

## [0.26.16] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.26.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.26.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.26.13] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [0.26.12] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

## [0.26.11] - 2026-11-06

### Fixed

- `/machine-health:setup` hands over the `plugin configure` and `plugin install` commands with `<marketplace>` left as written unless the owner named the marketplace, and no longer searches manifests, the plugin cache or settings for the name.

## [0.26.10] - 2026-11-06

### Changed

- The audit and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Six of the eleven legacy cases become five new cases: `audit-admin-check-unknown-no-uac` (an admin-gated check reports UNKNOWN with `needs_admin`, the run raises no consent prompt, and the elevated pass waits for the owner's yes), `audit-no-mid-run-prompt` (the run never stops to ask for input), `setup-check-reads-state-first` (bare setup reads the shipped catalog and reports the current state before offering changes), `setup-shipped-catalog-edit-refused` (a request to edit the shipped catalog gets the minimal overlay entry instead, merging two legacy cases) and `setup-report-dir-plugin-configure` (the report folder is the `report_dir` plugin option, changed through `plugin configure`). The other five were already covered by `audit-markdown-report-no-model-html`, `audit-macos-reports-unknown-and-stops`, `audit-unapproved-remediation-surfaced`, `audit-history-correction-appends` and `setup-apply-blanket-approval-refused` (a case tagged unmeasurable, so the explicit-yes approval boundary has no measured case in the Linux sandbox); `audit-markdown-report-no-model-html` gains a grader that the report lands under the configured report root. The setup cases give the state folder as facts and grade the proposal, because a run cannot write its plugin data folder. Both `evals.json` files are deleted.

## [0.26.9] - 2026-11-05

### Fixed

- `/machine-health:audit` names its reference files and per-OS orchestrators by their `${CLAUDE_PLUGIN_ROOT}/skills/audit/` path, reads them with the `Read` tool, runs `uname -s` as its own Bash call, and never lists the plugin directory or reads its files through Bash, Glob or Grep ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)).

## [0.26.8] - 2026-11-05

### Changed

- Shared `view-builder.mjs` synced where this plugin carries it ([#13437](https://github.com/melodic-software/claude-code-plugins/issues/13437)): the planning plan kind now reads PLAN.md; no other change to this plugin.

## [0.26.7] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced
  ([#12656](https://github.com/melodic-software/claude-code-plugins/issues/12656)): a copy button
  that also carries `data-rv-record` copies the reader's choices as a fenced `page-input` block.
  The checkup page carries no such button, so it behaves as before.

## [0.26.6] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [0.26.5] - 2026-11-04

### Changed

- Shared `view-runtime.js` and `view-builder.mjs` synced where this plugin carries them: the theme toggle binding (`data-rv-theme`, system by default) and the redraw binding (`data-rv-shows` with `data-rv-example`, client-only) (#12654); no other change to this plugin.

## [0.26.4] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [0.26.3] - 2026-11-04

### Changed

- Shared `view-builder.mjs`, `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the view-kind registry and `render(laneId, kind, record)`, the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

- `setup` no longer states which settings file either `plugin configure` route writes. It keeps
  the scope and failure-signal guidance with their reasons, and points at the `plugin configure`
  and `plugin install` sections of the plugin commands reference.
- The Windows check catalog's environment and PATH health entry no longer names the System
  Properties editor as the source of the 2047 User Path `CRIT` threshold; it keeps that further
  appends are silently discarded.

## [0.26.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.26.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.26.0] - 2026-11-02

### Added

- A custom check the custom-check clamp caps now carries `clamped_from`, the severity it computed before the cap, beside `severity` in the result and in `latest.json`. A result the clamp leaves alone has no `clamped_from`, and the clamp drops one a custom script emitted itself. The note stays.
- `/machine-health:setup apply review-check=<check-id>` records the owner's review of one custom check in `approvals.json` (`reviewed_checks`, written by `Set-ApprovalState -Action review-check`), and the audit then leaves that check's CRIT at CRIT. `unreview-check=<check-id>` withdraws the review. Only a custom check the overlay registers can be reviewed; a wildcard, `all` or a list of ids is refused. An audit run never writes a review, and an unreviewed custom check is clamped as before.

## [0.25.0] - 2026-11-01

### Added

- The bundled view builder (`lib/view-builder.mjs`) takes an optional `title` and writes it into the page's `<title>` as escaped plain text, with whitespace collapsed and the text cut to 80 characters (rendered-views rule 5). Pages built without one keep their template's title.

### Changed

- The audit skill's maintainer README calls its `evals/evals.json` legacy and points new eval cases at the plugin root's suite, instead of saying the skill-quality gate requires the file.

## [0.24.5] - 2026-10-30

### Changed

- `/machine-health:setup apply` names `claude plugin configure machine-health@<marketplace> --values-stdin` as the preferred headless way to change `report_dir`, and keeps the `claude plugin install --config` rerun as the fallback for a Claude Code release without `plugin configure`, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [0.24.4] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

### Removed

- The audit no longer writes its own static HTML view of the health report in step 6; the dated markdown report and the built decision page are its outputs (#9252).

## [0.24.3] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.24.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.24.1] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.24.0] - 2026-10-27

### Added

- `/machine-health:setup apply` takes `exclude-service=<name>` and `include-service=<name>`: `Set-ApprovalState` gains the `exclude-service` and `include-service` actions, which add a name to `approvals.json` `check_overrides.services.service_exclusions` (one already listed in any case is skipped) and remove it in any case, under `approvals.lock`, checked against the schema and replaced atomically like mutes and approvals. A blank name, one over 256 characters, one with leading or trailing whitespace, or one holding `/`, `\` or a control character is refused and nothing is written; including a name that is not listed throws.

### Changed

- `service_exclusions` is no longer the one key the owner edits by hand: the `approvals.json` schema description and `approvals.md` now say setup writes it.

## [0.23.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.23.0] - 2026-10-27

### Changed

- **`/machine-health:setup check` offers to refresh a stale monthly wrapper copy.** When step 6 finds the copy in `<StateBase>/scheduler/` differs from the plugin's template, it offers the refresh and, only on the owner's yes, rewrites the copy alone (not the task) and reports whether it is now current. A plugin update no longer leaves the scheduled run on an old wrapper until `schedule` is rerun.

### Fixed

- **`Install-MonthlyRun` writes the wrapper copy atomically.** It writes through `Write-StateFile` (a temp file in the same folder, then a swap) instead of copying in place, so an interrupted write leaves the old copy or the new one, never a partial file.

## [0.22.0] - 2026-10-26

### Changed

- `elevation-matrix.md`'s residual risk now covers only files changed before prepare, variables `pwsh` reads at startup, and a `pwsh` under the user profile. The audit skill's "Show and ask" step and the elevation banner describe the launcher script to match.

### Fixed

- The README's `/machine-health:setup` row now names all four actions: `picks` and `schedule` join `check` and `apply`, each with what it does.

### Security

- The elevated pass now runs a copy of its files instead of the install tree. The launcher script `New-ElevatedLaunch` writes carries the new `Invoke-ElevatedBootstrap` and a manifest of SHA-256 hashes, taken at prepare time, for the orchestrator, the lib and check scripts, `catalog/checks.jsonc` and `catalog/schemas`. The bootstrap reads each file once and exits 4, copying and running nothing, when one is missing or changed. Otherwise it writes the checked bytes into a new folder under ProgramData that only Administrators and SYSTEM can open, runs the orchestrator from there, and removes the folder.
- Before any module loads, the elevated pass sets `PSModulePath` to machine-wide module folders and gives `Path` and each `HKCU\Environment` variable its system value, or removes it. Prepare refuses a listed file whose name the bootstrap would refuse. `Invoke-CheckWithTimeout` hands each check job the caller's `PSModulePath`, so the pin holds inside checks. A module installed only for the current user, such as PSWindowsUpdate for the drivers check, is no longer seen by the elevated pass.

## [0.21.1] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.21.0] - 2026-10-24

### Added

- A scheduled run researches up to five findings that are new since the previous run through `/discovery:research`, writes the notes to `discovery-<runStamp>.md` beside the report, and grounds its TODO.md check proposals with sources.

### Changed

- The monthly checkup runs in auto mode: the Task Scheduler wrapper is a static copy that starts `claude -p` with a 90-minute limit, without the exact allow rules or the deny settings file. Rerun `/machine-health:setup schedule` to replace an installed copy.
- The Desktop scheduled task offers Auto mode only.

### Removed

- The legacy TODO.md-to-approvals migration: approvals come only from `/machine-health:setup`.

## [0.20.2] - 2026-10-23

### Fixed

- README states the Windows check count as 27, matching the catalog (it said 19).

## [0.20.1] - 2026-10-23

### Removed

- `check_overrides.event-log-errors.noise_allowlist` is no longer documented: no check ever read it. The schema still accepts it, now described as ignored, so an existing file that holds it keeps validating.

### Fixed

- `Restart-StoppedService` now honors `approvals.json` `check_overrides.services.service_exclusions`: a stopped service whose name matches an entry (exact name, any case) is never started and gets no attempt record, and the run log records the skip. The key was documented before but nothing read it.
- The `approvals.json` schema description now says the file is written by `/machine-health:setup` and the first-run migration, not by hand.

## [0.20.0] - 2026-10-22

### Added

- Each audit run ends with a short report of at most 12 lines, printed by `scripts/windows/Format-ShortReport.ps1` from `state/latest.json`: host and run id, elevation, severity counts and the change since the prior run, the worst three CRIT or WARN summaries, the intruder headline (Defender detections, exposed unsigned or user-writable listeners, unexpected path exclusions, each "not read" when its source was not read), the largest unmuted folder, and the report and decision-page paths. Its first line is always `machine-health checkup <host> <run_id>`, and every machine-derived string is collapsed to one line.
- `/machine-health:audit --scheduled` marks an unattended run: `top-processes` samples for 60 seconds, the elevated pass is never offered, discovery only proposes checks in the report and `TODO.md` (it authors and registers none), and the short report is the whole final message.
- `/machine-health:setup schedule` creates the monthly checkup, only on the owner's yes: a Claude Desktop scheduled task (Custom cron `0 9 1 * *`, Auto or Manual plus one Run now), or a Task Scheduler task running a wrapper copied to `<StateBase>/scheduler/monthly-run.ps1`. The wrapper runs `claude -p "/machine-health:audit on-demand --scheduled"` in dontAsk mode under a time limit, allowing only Read, writes to `TODO.md` and the two audit commands exactly as the audit prints them, with the plugin root, state folder and report folder setup wrote into the copy, run through the Bash tool, with deny rules for git, gh, download commands, subagents and other writing tools from `<StateBase>/scheduler/scheduled-settings.json` (no web tools, no MCP servers), and writes `<StateBase>/logs/monthly-run-<runStamp>.status.json`, which counts the run ok only when claude exits 0, reports no error, opens its result with the short report's first line naming this run, and leaves a newer `latest.json`. Setup refuses the fallback for a synced or `--plugin-dir` state folder, and either route for a plugin root, state folder or `report_dir` folder holding a single quote (`'` or U+2018 to U+201B), a control character, a line break or one of `% & | < > ^`, since the scheduled audit types them inside quotes, and shows the report folder the monthly runs write to.
- Setup `check` reports the newest monthly-run status file, failing it when it is more than 35 days old or unreadable, fails a wrapper copy that never produced a status file in 35 days, and fails a copy left stale by a plugin update until `schedule` runs again. Before creating either task, `schedule` shows the owner their own allow rules that grant shell, write or network actions.
- `Invoke-MachineHealthCheck.ps1 -OutputBase` is optional: omitted or blank, reports go to `$env:USERPROFILE\Documents\MachineHealth`, the audit's default, so a scheduled run with `report_dir` unset leaves it out instead of typing a path it cannot resolve.
- `state/latest.json` records the run's `run_stamp`, `report_path`, `page_path` and `cadence_deferred_count`.

### Changed

- The audit skill runs the orchestrator as a background command, and skips discovery writes when the state folder sits under a cloud sync root.

### Fixed

- Report, decision-page and battery-report file names use the Gregorian calendar whatever the current culture.

## [0.19.0] - 2026-10-22

### Added

- Each audit run builds a decision page, `<StateBase>/views/checkup-<runStamp>.html`, with the shared view builder: every check's items, worst first, a "Mute this item" pick on each item that has a stable key, a pick per remediation, a note field, and a button that copies the picks. Machine-derived text reaches the page only as data rendered as text, and a Defender exclusion's value is withheld from the page, its data and its id map, as it is from the report. The page sits beside its data and an id map, and the report's new "Decision page" section names it. Only the newest 12 runs' pages are kept; older ones are deleted by their exact paths after a successful build. Without Node.js the run logs `checkup_view_skipped node_missing` and the report says no page was built.
- `/machine-health:setup picks` resolves a pasted payload against the id map of the run its `run:` line names. It refuses the whole payload when that line is missing or the map is gone, refuses any pick the map does not hold, lists the rest with the run's time, and writes mutes after one yes (with "drop N, M") and each approval after its own yes, through `Set-ApprovalState`.
- Setup `check` validates `state/mutes.json`: its schema, the key shape, the key's kind and the check id.

### Changed

- The `node` prerequisite's degrade text now says that without Node.js no decision page is built.

## [0.18.0] - 2026-10-22

### Added

- The audit can run an optional elevated pass for the admin-gated checks. The session writes a one-command script under `<StateBase>/logs/`, shows it with its SHA-256 and launch string, and launches it behind UAC only after the owner's own yes in that session, never under `--scheduled` and never from a subagent. The elevated side checks the hash over the bytes it runs, runs only the elevation-matrix checks, and writes only the result file the session pre-created, refusing a reparse point, a non-disk handle or a swapped file. A standard run imports it with `-ElevatedResultPath` only when it was written with an admin token by the same user, replacing its own results per elevation-matrix check and listing them in `latest.json`'s `elevated_checks`; a refused file adds one UNKNOWN `elevated-pass` result. A state or report folder whose path holds a single quote or a control character cannot use the pass.

### Changed

- The non-elevated banner and the report's elevation block now point to the elevated pass instead of printing a transcript-based command to run from an elevated terminal.

## [0.17.0] - 2026-10-22

### Added

- Finding mutes: a new `<StateBase>/state/mutes.json`, validated by `catalog/schemas/mutes.schema.json`, records list items the owner has marked as expected. Each item is named by a stable FindingKey; the orchestrator reads the file without creating or migrating anything and passes each list-style check its muted keys as a `-MutedKeys` argument, and a muted item stays listed but no longer counts toward the check's severity. `approvals.json` and its schema are unchanged. A downgraded plugin ignores mutes.json, so muted items raise severity again until the upgrade; nothing FAILs and nothing is stripped.

- New `storage-top-n` check (category `storage`, no admin): lists the 15 largest folders directly under `%USERPROFILE%` and under the reclaim locations (`%TEMP%`, your Recycle Bin, `%ProgramData%\Package Cache`, `Windows.old`), each as a mutable INFO item with its logical size, its allocated size when it holds at most 10,000 files, and a reclaim hint. The scan never descends a OneDrive sync root or any other junction or symlinked folder and never opens a file for its content, so cloud-only files are not downloaded; each skipped sync root is listed as "skipped: cloud sync root". One 60-second budget covers the whole scan; a cut scan says so in `scan_complete`.

- `/machine-health:setup apply` takes `revoke=<remediation>` to withdraw an approval and `unmute=<key>` to remove a finding mute under every check.
- One audit runs at a time per state folder: a second run emits a complete run snapshot with one UNKNOWN `run-lock` result naming `state/run.lock` and writes nothing; the lock is released on every exit path.
- A state folder that a OneDrive variable names, or that sits under one, is detected: the run still runs the checks and writes the markdown report, adds one UNKNOWN `state-location` result, and creates or writes nothing else under the state folder (when the report folder is inside it, the report is still written there); a report folder under a sync root only warns. A folder under a reparse point carrying a cloud attribute only warns.

- The audit adds `startup-items`, which lists everything that starts at logon (Run and RunOnce keys, Startup folders, logon tasks) with its Task Manager enabled state, and `app-last-use`, which lists installed apps with "no launch recorded since" the date the launch records begin; the startup inventory moves out of `services`.

- **New checks: `browser-extensions`, `network-listeners` and `firewall-rules`.** The audit now lists every Chrome, Edge and Firefox extension plus the browsers' forced-install policies, every listening port with the program that owns it, and the inbound allow firewall rules that did not ship with Windows, noting rules whose program is gone; each entry can be muted, and unpacked, sideloaded or high-permission extensions and exposed unsigned listeners raise a warning, while firewall rules stay informational.

- Two new checks and a report appendix for list items: `top-processes` names what is using the CPU and memory over a sampled window (set by the orchestrator's new `-SampleSeconds`; disk latency is graded only on a sustained window), graded against Microsoft Learn's Windows Server bands and labeled as such; `backup-status` reports whether anything backs the machine up (system image, restore points, File History, Windows Backup, OneDrive Known Folder Move), with restore points and wbadmin read only elevated; and every list-style check's items now appear in the report appendix by title, severity and muted state, never showing a Defender exclusion's value.

### Changed

- The pre-run elevation banner's "Covered non-elevated" list now names every enabled check that runs without admin, read from the catalog, instead of a fixed list that had fallen behind; `reference/windows/elevation-matrix.md` points to `Get-ElevationMatrix.ps1` instead of keeping its own copy of the table.

- `approvals.json` is now read with `FileShare.ReadWrite | FileShare.Delete`, so a writer replacing the file no longer makes a run fall back to "nothing approved".

- `approvals.json` and `mutes.json` are written only through `Set-ApprovalState`, which holds `state/approvals.lock`, validates the schema before writing, and replaces the file atomically; the one-time TODO.md migration uses the same replace. Hand edits of either file are unsupported while an audit or setup session runs.

- `defender` now reads detection history from the Defender event log, so detections older than Defender's own purge window still show: a recent detection with no recorded remediation is CRIT, a remediated one WARN, an older one INFO, a recent path exclusion added outside the known-safe list WARN, and a log too short to cover the window is never OK; `defender-exclusions` lists each exclusion as a mutable item and reports `list_state: masked` when the lists are hidden instead of a reading. Exclusion values land in `latest.json`, the run's stdout snapshot (and so the agent's context) and the elevated run's result and log, and stay out of the markdown report, which shows counts only; the audit skill now treats every machine-derived string as data, never instructions.

## [0.16.10] - 2026-10-20

### Fixed

- The Windows check catalog's pointer for background-task output now asks whether the running Claude Code version caps a task's output, matching what the live "How backgrounding works" section covers, with a refreshed as-of date.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.16.9] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.16.8] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.16.7] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- The audit and setup skills, the README and the Windows check catalog no longer restate how Claude Code names a plugin's data directory or quote the manifest reference on plugin variables. They point at the live sections with an as-of date and recheck trigger. The setup skill and the README keep the `-inline` name a `--plugin-dir` session gets as an observation the docs do not cover, citing the 0.7.0 CHANGELOG entry and a `setup check` probe as its recheck; the audit skill keeps its observation that the Bash tool can carry another plugin's `CLAUDE_PLUGIN_DATA` and now names the probe step that produced it. The catalog's `$CLAUDE_JOB_DIR/tmp` contrast now cites the agent-view section that documents its cleanup.
- The Windows check catalog no longer says `DISABLE_AUTOUPDATER` freezes the installed binary; the environment-health note points at the setup page's "Disable auto-updates" section, which says the variable stops only the background check.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **A failed CISA KEV fetch no longer reads as a clean KEV check in `winget-upgrades` ([#6505](https://github.com/melodic-software/claude-code-plugins/issues/6505)).** `Get-CisaKevCache` now tags its result `fresh`, `stale`, `unavailable` or `empty`, with the list's age and the fetch error. With upgrades pending and no usable KEV list, the check reports `UNKNOWN` with `ran_successfully: false` and the cause in `error`, keeping the measured upgrades in `detail`, where it used to report a count-only `INFO` or `WARN` at full confidence. A stale fallback list keeps its severity but is named in the summary, `notes` and `detail.kev_cache_state`.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.16.6] - 2026-10-10

### Changed

- **The macOS and Linux porting stubs are now `not-implemented.md`**, renamed from `NOT_IMPLEMENTED.md` under `reference/` and `scripts/` so every markdown file in the repository is lower-kebab-case (ADR 0059). The skill's stop rule, OS table, READMEs, references, and evals name the new file.

## [0.16.5] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.16.4] - 2026-10-04

### Changed

- The audit README's new-check steps name the repo's release record (a version bump plus CHANGELOG entry, or a changelog fragment where the repo uses them) instead of a version bump.

## [0.16.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.16.2] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.16.1] - 2026-10-04

### Fixed

- **`claude-temp-root` walk streams each directory instead of listing it whole first ([#6036](https://github.com/melodic-software/claude-code-plugins/issues/6036)).**
  The walk read each directory to the end with `Get-ChildItem` before its per-entry budget test ran, so one directory with hundreds of thousands of entries, or on a slow share, held it past the 60-second budget toward the orchestrator's 90-second kill.
  Every level of the walk is now streamed and tested per entry, the same way the 0.16.0 task-output listing is.
  What the walk counts is unchanged: hidden and system files, reparse points skipped below the session level, and unreadable paths counted and reported as `UNKNOWN`.
  On a walk cut off by the budget, `detail.project_key_count` now counts only the project keys reached, so it is a floor like the other partial figures.

## [0.16.0] - 2026-10-04

### Added

- **`claude-temp-root` names runaway background-task output files ([#6036](https://github.com/melodic-software/claude-code-plugins/issues/6036)).**
  Before its walk, the check lists `<root>/<project-key>/<session-id>/tasks/*.output` from metadata alone and reports the five largest in `detail.largest_task_outputs`.
  One output of 1 GB or more is now a `WARN` whose summary names the file and counts every other output over the threshold (`detail.task_output_over_count`). When the walk runs out of budget, the result stays `UNKNOWN` but the list and the named file still ship.
  The listing streams each directory and tests its 20-second cap per entry, so one huge `tasks` directory cannot hold it past the cap. A listing cut off at the cap is `UNKNOWN` even when the walk completes, because the outputs it never reached could be over the threshold.

## [0.15.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.15.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.15.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.14.10] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.14.9] - 2026-10-02

### Changed

- The `report_dir` description fits the 300-character limit of the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`); the example report file name moves to the README's
  "Option details".

## [0.14.8] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.14.7] - 2026-09-29

### Fixed

- **audit:** the discovery probes use the catalog check ids (`container-disk-usage`), so a probe
  and its check share one id.
- **audit:** `TODO.md` proposals are written under the state directory instead of the skill root,
  a first-run winget proposal is queued there, and the report's open questions list the queued
  proposals. The skill body says the orchestrator writes only that first-run proposal. The
  one-time approvals migration now reads checked boxes from `<StateBase>/TODO.md` (through
  `Get-ApprovalState`), so a legacy `TODO.md` in the skill directory no longer migrates.
- **audit:** the environment check summary reports persisted PATH and process PATH shadowing in
  separate clauses, and its script header says the shadowing pass walks the process PATH.
- **audit:** the at-a-glance Trend column uses the report template's glyphs: `↑` worsening, `↓`
  improving, `→` steady, `·` no prior value to compare, with the signed delta after a moving
  metric's arrow. It replaces a constant `-`.
- **audit:** the elevated re-run banner captures the run's output stream to a transcript under the
  state root's `logs` folder. The banner and coverage note say the transcript omits the stderr
  banners.
- **audit:** the DNS health check's reproduce command and its catalog entry use a valid
  `Test-Connection` invocation for the gateway probe, limited to the selected default route.
- **audit:** the reliability check's recorded command and its catalog entry show the client-side
  7-day `Where-Object` cutoff the script runs, not a server-side `-Filter`.

### Changed

- **audit:** the Windows check catalog documents checks 9 through 16 with the thresholds each
  `Test-*.ps1` applies.
- **audit:** the skill body records that `CLAUDE_PLUGIN_DATA` is present in Bash-tool commands, with
  its basis, as-of date, and recheck trigger. Two other gotchas are recorded in references:
  `elevation-matrix.md` (reading an elevated run back through a transcript) and
  `discovery-guide.md` (`chezmoi status` marks always-run scripts on every run).
- **audit:** the egress-allowlist guardrail in the skill body and the README's network posture say
  the allowlist is enforced and logged only for calls routed through `Invoke-AllowlistedWeb.ps1`.
- **audit:** the README states that the test runner caps Pester at 5.x.

## [0.14.6] - 2026-09-29

### Fixed

- **audit:** the trend rule no longer raises a `winget-upgrades` WARN that carries a CISA KEV
  name match (`kev_match_count` > 0) to CRIT when `upgrades_count` rises by 5 or more. The match
  is name-only evidence, so a count trend cannot make it CRIT. A WARN from more than 10 apps behind
  with no KEV match still follows the generic rule.

### Changed

- **audit:** the KEV feed schema and Defender platform folder claims in the check catalog carry a
  basis, an as-of date, and a recheck trigger. The correlation rule for KEV plus old updates no
  longer says `winget-upgrades` is already CRIT, and the envelope header says why each check sets
  `$PassThru`. Pester now covers the KEV trend exception, the `winget` CLI fallback `Failed` and
  `NonZero` branches, and that every check dot-sources the shared envelope.
- **audit:** the guide for adding a check and the Windows check catalog name the envelope contract
  (`Invoke-HealthCheckEnvelope.ps1`) instead of `Write-HealthResult.ps1`.
- **setup:** the argument hint lists `disable=<check>`, `deprecate=<check>`,
  `demote=<check>` and `approve=<remediation>`, the only forms the body accepts.

## [0.14.5] - 2026-09-28

### Changed

- **Argument hints** on `setup` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.14.4] - 2026-09-28

### Changed

- **audit:** Windows lib modules that start a native tool (`nvidia-smi`, `pnputil`, the
  `winget` CLI fallback) call `Invoke-NativeCommand` with one string per argv entry (#3423). A
  tool missing from PATH returns `source: absent` and a non-zero exit returns `NonZero`; callers
  keep the fallbacks they already had. CheckResult is unchanged.

## [0.14.3] - 2026-09-28

### Changed

- **audit:** the Windows checks share one result envelope (#3451).
  `Invoke-HealthCheckEnvelope.ps1` owns the stopwatch, the outer catch, the
  UNKNOWN fallback, the duration stamp, and the result write. Each check
  dot-sources it and supplies its id, category, commands, and body, so a check
  cannot drop part of the envelope. The body still runs in the check's own
  scope, which is what lets Pester mocks resolve. Emitted results keep the same
  fields, status vocabulary, and duration semantics.

## [0.14.2] - 2026-09-28

### Fixed

- **audit:** PATH scope matching treats `/` and `\` as the same directory. An expanded
  `REG_EXPAND_SZ` entry such as `%SystemRoot%/System32` was compared with the live process
  PATH, which uses backslashes, so the winning directory was labeled `unknown`.

## [0.14.0] - 2026-09-28

### Added

- **audit:** every finding block in the markdown report now carries its evidence, a compact
  `| Detail | Value |` table of the check's detail (scalars first, lists as a count with a short
  preview, cut at 10 rows). The appendix adds the CISA KEV matches behind a `winget-upgrades`
  finding and the CodeIntegrity events behind a `drivers` finding. Before, both lived only in
  `latest.json`.
- **audit:** a custom check registered through the catalog overlay is capped at WARN until
  `history.jsonl` shows it reporting OK or INFO in 3 runs, and the report marks it `[custom]`
  in the at-a-glance table and its finding heading. History lines gain `check_severities`, each
  successfully-run check's final severity, which the cap counts from. Shipped checks are unaffected.
- **audit:** a WARN or CRIT finding with no trend history says it is a single reading.

### Changed

- **audit:** `winget-upgrades` reports a CISA KEV match as WARN, not CRIT. The match is on the
  winget id and never compares the installed version, so it cannot tell a vulnerable build from
  one patched years ago. The summary lists the matched CVEs, each match records
  `match_basis: name-only`, and the "upgrade(s)" figure counts distinct upgrades
  (`kev_upgrade_count`) instead of KEV rows.
- **audit:** `drivers` drops CodeIntegrity events whose every image sits under the active
  Defender platform folder, the routine shape of a platform rollover, and reports the excluded
  count. A surviving event is WARN; the trend engine raises it to CRIT only when events repeat
  across consecutive runs with a newer event since. `check-catalog.md` §8 now documents that tier.
- **audit:** `severity-rubric.md` and the skill body now say trend adjusts severity upward only.
  They described a downgrade-on-revert rule the trend engine never implemented.

### Fixed

- **audit:** `defender-exclusions` no longer reports "1 unexpected Defender path exclusion(s)" on
  a host with none. `Get-MpPreference` returns `$null` there, and the check counted it as an entry.

## [0.13.3] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.13.2] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.13.1] - 2026-09-23

### Fixed

- The test helper module `Mock-Helpers.psm1` no longer calls `Export-ModuleMember`, which
  triggers an intermittent PSScriptAnalyzer 1.25.0 NullReferenceException. It still exports
  the same 14 functions.

## [0.13.0] - 2026-09-23

### Changed

- The report template moves "Open questions for the operator" to directly under the run header,
  ahead of the findings.

## [0.12.26] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.12.25]

### Changed

- The fifty Windows Pester suites derive their roots, dot-source the helpers and build their as-object wrapper through one Initialize-CheckSuite preamble; the unused Get-EgressAllowlist and Get-ElevationMatrixByCheckId functions and their three tests are removed. The remaining 445 results match the previous run exactly.

## [0.12.24]

### Changed

- The nineteen Windows check scripts derive the skill root through one Resolve-SkillRoot helper and emit their result through the shared Write-HealthResult tail instead of restating both blocks locally. Output objects are unchanged.

## [0.12.23]

### Changed

- Hoist the redaction cycle guard, drop redundant replace pre-checks and unreachable null branches, and simplify the banner capture and health-result fixtures in the test helpers (behavior unchanged).

## [0.12.22]

### Changed

- Classify event-log noise in one pass, merge the severity tallies in the orchestrator, collapse the PATH normalization loops and inline single-use intermediates in the Windows checks (behavior unchanged).

## [0.12.21]

### Changed

- Fold the single-line error helper into the workflow error writer, share the stopped-then-running service mock factory, collapse the dead remediation else-arm and drop an unused wrapper parameter in the test runner and remediation suites (behavior unchanged).

## [0.12.20]

### Changed

- Share the fixture token expander, add BitLocker-volume and KEV-cache mock factories and drop a dead sort in the Windows check suites (behavior unchanged).

## [0.12.19]

### Changed

- audit Windows lib suites: Get-RunDelta and Get-CisaKevCache share their prior-run and KEV payload builders, Get-ApprovalState computes its approvals path once, and the Merge-CatalogOverlay, ConvertTo-TopMetrics and Read-HistoryJsonl suites drop unused builder parameters and a dead warning-variable seed. Same tests, same assertions.

## [0.12.18]

### Changed

- audit Windows lib: ConvertTo-TopMetrics.ps1 drops an always-true property-collection guard, Assert-CatalogEntry.ps1 flattens a nested deprecation check, Get-ApprovalState.ps1 inlines a single-use splat, two verbose messages are inlined, and six files correct stale help text and change narration in comments. No behavior change.

## [0.12.17]

### Changed

- audit Windows lib: Write-ElevationBanner.ps1 builds the rerun command once and appends the state base when present, New-InvalidCatalogEntryResult.ps1 drops a redundant parenthesis pair, and Merge-CatalogOverlay.ps1 trims stale change narration from a comment. No behavior change.

## [0.12.16]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.12.15]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the audit skill's README, its shared catalog overlay, discovery guide, remediation
  philosophy, report template and severity rubric, the Windows check catalog, elevation matrix and
  remediation policy, and the Linux and macOS not-implemented notices) are rewritten as a comma, a
  period, a colon where a definition or list follows, or a restructured sentence. No check, severity
  tier, elevation requirement, or remediation step changed.
- **The emitted report template is rewritten with the prose around it.** The fenced ```markdown
  block in `reference/shared/report-template.md` is not an example: `Get-ReportTemplate` in
  `scripts/windows/Invoke-MachineHealthCheck.ps1` extracts it by regex and renders the actual
  report from it. Its headings now read `# Machine health: {{hostname}}, {{run_id_date}}` and
  `#### {{check.id}}: {{check.summary}}`. The fence markers and every `{{placeholder}}` are
  unchanged, and the extraction was re-run against the edited file to confirm it still matches.
- **Every `## N.` heading in `reference/windows/check-catalog.md` is untouched.** Those are anchors
  that `catalog/checks.jsonc` `severity_rules` and the check scripts' header comments point at, so
  they are addresses rather than prose. None carried an em dash.
- **Reflexive `load-bearing` and `seam` become the concrete thing each stood for**, including in
  two released entries that used the word to describe their own diffs.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.12.12]`, `[0.12.0]`, `[0.11.16]`, `[0.11.12]`, `[0.11.10]`, `[0.11.1]`, `[0.11.0]`,
  `[0.10.4]`, `[0.10.2]`, `[0.10.0]`, `[0.9.0]`, `[0.8.1]`, `[0.8.0]`, `[0.7.1]`, `[0.7.0]`,
  `[0.6.0]`, `[0.5.0]`, and `[0.2.0]`. Wording only; every entry's facts are unchanged.

## [0.12.14]

### Changed

- `ConvertFrom-Jsonc.Tests.ps1`'s backslash-backslash case uses `C:\Users\<user>` as its subject.
  It is still a Windows user-home path with doubled separators, which is the whole of what the
  test exercises, and the org machine-specific-path detector no longer reads it as a leaked path.

## [0.12.13]

### Changed

- **audit:** `references/shared/discovery-guide.md` attributes catalog and `TODO.md` writes to the
  skill's post-run step, matching `Invoke-Discovery.ps1`, which only probes and reports.
  `references/shared/approvals.md` states the state-root design's properties in the present tense,
  frames the checkbox migration by its trigger condition, and lists known limits without version
  pins. `references/shared/correlation-rules.md` names which rule is implemented instead of a
  version label. `references/windows/check-catalog.md` states the KEV match rule and the drive-root
  residue shapes as current facts, and the `DISABLE_AUTOUPDATER` note without the motivating
  incident. `references/windows/remediation-policy.md` points at the approvals reference for the
  checkbox carry-forward instead of restating it. Both `scripts/*/NOT_IMPLEMENTED.md` stubs gate
  their removal on the current catalog instead of a stale count of eight. The description names
  the intent categories with fewer example phrases.
- **setup:** the split-state-root paragraph states the stray-root rule without narrating the
  earlier version or the retirement-manifest rationale.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.12.12]

### Changed

- **Three hashtable literals aligned and `$matches` given its canonical casing.** The `detail`
  literal in `Test-Reliability.ps1`, the finding literal in `Test-EnvironmentHealth.ps1` and the
  correlation-rule literals in `Invoke-FindingCorrelation.ps1` had assignment operators at
  inconsistent columns; `Get-DriverStoreInventory.ps1` reads the automatic variable as `$Matches`,
  the spelling the rest of the tree uses. Whitespace and casing only: PowerShell resolves variable
  names case-insensitively, so no key, value or emitted record changed. Three agents read all 67
  files across the audit skill and changed six lines between them; almost every line here is doing
  work, including guards that only look redundant, because `@($false)` unrolls falsy and a
  companion `-and $x.Count -gt 0` clause is therefore not a duplicate test.

### Notes for maintainers

- **`Restart-StoppedService.ps1`'s `ShouldProcess` gate is untested.** Replacing it with
  `if ($true)` breaks no test, and under `-WhatIf` the original skips `Start-Service` while the
  mutant actually restarts the service. No test anywhere passes `-WhatIf` or `-Confirm`.
- `detail` is a plain hashtable, so its JSON key order varies per process; anything comparing that
  order across runs is relying on nondeterminism.

## [0.12.11]

### Fixed

- **The test runner now pins Pester to v5 instead of taking the newest
  installed.** `Invoke-MachineHealthTests.ps1` selected its module with
  `Sort-Object Version -Descending | Select-Object -First 1` and imported it
  with only a `-MinimumVersion`, so a machine carrying both 5.7.1 and 6.1.0
  imported 6.1.0 for suites written against v5. Selection is now a version-range
  filter with a matching `-MaximumVersion` on the import. Reproduced on a
  two-version host before and after: the old runner imported 6.1.0, the new one
  imports 5.7.1, and a v6-only host now fails loudly instead of running the
  suites under the wrong major.

### Changed

- **Audit test-harness tidyings from the repo-wide sweep.**
  `Clear-TempFiles.Tests.ps1` rewrites a history-narration comment as
  present-tense rationale and states the reason the original omitted (deleting
  through a reparse point would reach files outside the temp tree);
  `Mock-Helpers.psm1` normalizes its one comment em dash to the `--` form used
  elsewhere in this plugin. Both proven comment-only by AST token comparison.
  Pester 5.7.1: 34 passed, 0 failed across the Linux-runnable suites.

## [0.12.10]

### Fixed

- **The elevation banner's rerun command now uses a PowerShell backtick continuation.**
  `Write-ElevationBanner.ps1` emitted a bash-only backslash line continuation in the
  command it tells the user to paste into an elevated pwsh session; no environment
  existed where that worked. Now matches the file's own docstring spec and
  `references/windows/elevation-matrix.md`.

### Changed

- **`Invoke-AllowlistedWeb.ps1`** drops the no-op `UseBasicParsing` splat entry and a
  dead `$parsed` initialization, and its copy-not-reference test gains
  mutation-verified assertions (a reference-returning regression now fails the suite).

- **Audit lib tidyings from the repo-wide sweep.** `Get-CisaKevCache.ps1` drops the
  `UseBasicParsing` switch from its web-request splat (a documented no-op on the
  PowerShell 7.4 floor the file requires); `Get-GpuDriverInfo.Tests.ps1` normalizes
  two comment em dashes to the tree's double-hyphen form. Linux-runnable Pester
  suites green before and after under the pinned Pester 5.
- **Checks tidyings (third wave).** `Test-EnvironmentHealth.ps1` removes a dead
  `$others` list (built, never read; suite 14/14); eight history-narration comment
  blocks across four checks and four suites rewritten to present-tense rationale;
  two detail-hashtable realignments; one stale It description corrected to match its
  assertion. Before/after Pester result sets byte-identical on this host.

## [0.12.9]

### Changed

- **audit:** add `argument-hint: "[weekly|on-demand|first-run] [--dry-run]"` so
  autocomplete shows the RunMode and dry-run arguments the skill already
  accepts (#3542).

## [0.12.8]

### Changed

- **audit:** rename the spoke directory `references/` to `reference/` so it
  matches the fleet majority (#3546). Orchestrator, checks, catalog pointers,
  and contributor docs (`AGENTS.md`, `README.md`) follow the new path.

## [0.12.7]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.12.6]

### Changed

- setup's split-state-root detection carries a rationale line: machine-scope surface, outside the repo-scope retirement schema per ADR 0018 (customization-consistency Phase 2c)

## [0.12.5]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.12.4]

### Fixed

- **`Test-SdkVersions` labels the oldest runtime by EOL date, not detection order.** The
  INFO summary used `$findings[0]`, which is first-detected (dotnet, then node, then
  python), not oldest. The contract test invokes the check script (global command
  shadows plus a mocked EOL table with dates relative to `Get-Date`) so a
  `$findings[0]` regression fails.
  `Add-SdkFinding` now allows an empty accumulator (`AllowEmptyCollection`); Mandatory
  on a `List` rejected the first insert and the inner catch reported zero SDKs.
- **`Test-Reliability` renders a null stability average as `n/a`.** The OK and INFO
  summaries interpolated `$stabilityAvg` directly, producing `Stability avg  / 10`.

## [0.12.3]

### Fixed

- **`ConvertFrom-WingetTextOutput` length-guards every column `Substring`.** A row that
  reached the Version column but stopped before Available threw, and the row-level catch
  dropped the package. Short rows now parse with empty later columns. The Available
  span also requires `$idxSource -gt $idxAvail`, matching the Version span, so a
  malformed header cannot subtract a negative length.

## [0.12.2]

### Fixed

- **`Get-CisaKevCache` refreshes an empty or whitespace cache file.** That path left
  `needsRefresh` false and `$cached` null, so a truncated cache never self-healed. Empty
  content now takes the same refresh path as a missing file.

## [0.12.1]

### Changed

- **`audit`: explicit `user-invocable: true`.** The documented default, now declared for
  fleet-wide explicit-key consistency; no behavior change.

## [0.12.0]

### Added

- **New check: `drive-root-litter` (catalog #19).** Reports unexpected files and directories at
  fixed-volume roots, the class a disk audit found as an empty `C:\tmp` path-translation artifact
  and a 0-byte `C:\log.txt` dropped by an elevated process with CWD `C:\`, so root droppings
  surface on a routine health run instead of only during a manual audit. The expected-entry set is
  data (`references/windows/drive-root-baseline.jsonc`), not script logic: the system drive gets a
  full baseline diff, non-system volumes report only known litter-name shapes (user content there is
  presumed intentional), and admitting a new legitimate entry is a data edit. Severity caps at WARN
  (≥10 residue entries) with INFO below. Root litter is tidiness, never CRIT. The check is excluded
  from the trend engine's generic upward upgrade. Output is deterministic (sorted residue, day-granularity
  `created` dates) so an unchanged dropping feeds `identical_streak` demotion instead of reading as
  news every run. Read-only, no elevation, Windows only; removal routes to `disk-hygiene:clean`.

## [0.11.18]

### Fixed

- **`audit`: `correlation-rules.md` names the correlation loader by its real name.** The doc said
  `Get-CorrelationRules`; the function `Invoke-FindingCorrelation.ps1` declares and calls is
  `Get-CorrelationRule` (singular). One-word doc fix, code authoritative.
- **`audit`: `Write-ElevationBanner.Tests.ps1` now actually captures the banner's output.** The
  banner writes through `[Console]::Error.WriteLine`, which bypasses PowerShell's error stream, so
  the old `2>&1` capture was always empty and the two "emits nothing" assertions could never
  fail. The suite now swaps `[Console]::Error` for a StringWriter (restored in `finally`), asserts
  the negative cases on the real capture, and adds a positive control proving the capture path
  sees the non-elevated banner. Suite: 5 vacuous checks before, 6 real ones after.
- **`audit`: `Restart-StoppedService.Tests.ps1` runs on Linux.** Pester cannot mock a command that
  does not exist, and Linux pwsh ships neither `Get-Service` nor `Start-Service`, so all 10 cases
  errored with CommandNotFoundException. BeforeAll now defines empty stub functions for both, the
  established pattern `Test-WindowsUpdate.Tests.ps1` already uses. The stubs shadow the real
  cmdlets on Windows too, so Pester builds its mocks from the param-less stubs everywhere; every
  case mocks both commands, the stub bodies never run, and all 10 cases pass identically on both
  platforms. 0 passing on Linux before, 10 after.
- **`audit`: `Scaffold.Tests.ps1` no longer fails on hosts with empty USERNAME/COMPUTERNAME.** The
  three redaction-fixture cases build payloads from those variables, which Linux leaves unset.
  BeforeAll now pins placeholder values only when the variables are empty and AfterAll restores
  the saved values, leaving the redaction helper and real Windows values untouched. 17 passing
  plus 3 environment failures before, all 20 after.

## [0.11.17]

### Changed

- **Test scaffolding sheds three dead pieces.** `tests/helpers/Mock-Helpers.psm1`
  drops the `New-MockWinGetPackage` factory nothing references (its own comment
  named tests that do not exist); `Test-WindowsUpdate.Tests.ps1` and
  `Test-WingetUpgrades.Tests.ps1` drop `Import-Module Mock-Helpers` lines whose
  suites use only inline objects and local factories; and
  `ConvertFrom-Jsonc.Tests.ps1` inlines a single-use intermediate to the form
  its sibling assertions use. All suite counts byte-identical before and after
  on this host (including the pre-existing Linux cmdlet-gap failures, which are
  unchanged and reported, not hidden).

## [0.11.16]

### Changed

- **Comment accuracy and formatting tidy in the Windows audit lib.**
  `Assert-CheckResult.ps1` gains the blank line after `#Requires` all 32
  sibling lib files carry; `Invoke-TrendAnalysis.ps1` drops one
  historical-residue comment sentence (the live newest-baseline rationale
  stays); `Clear-TempFiles.ps1` and `New-InvalidCatalogEntryResult.Tests.ps1`
  normalize comment em dashes to `--` per house style. Comment/whitespace
  only. AST-token comparison verified the executable content identical.

## [0.11.15]

### Changed

- **`Clear-TempFiles.Tests.ps1` now parses check output through the shared helper.** The suite
  inlined its own `($raw | Where-Object { $_ }) -join "`n" | ConvertFrom-Json` where sixteen sibling
  suites already dot-source `tests/helpers/Invoke-CheckScript.ps1` and call `ConvertFrom-CheckOutput`.
  The helper's body is that same expression, so the parse is unchanged; one copy of it disappears.
  Test-only, no product behavior change.

## [0.11.14]

### Changed

- **Authoring-doctrine pass over `skills/audit/README.md`.** Fixed counts and inventories that had drifted from the tree. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.11.13]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.11.12]

### Changed

- **Behavior-preserving simplification sweep, wave 7 (batch-simplify).** Two edits, each
  adversarially refutation-verified by empirical pwsh probes: Clear-TempFiles.ps1 drops a
  dead `$skippedReparse = $skipCounter.Value` sync-back (the `[ref]` writes through, and a probe
  confirmed identical `after.skipped_reparse` with and without); Invoke-MachineHealthTests.ps1
  hoists the duplicated failed-container predicate into one `$failedContainers` computed once
  behind the existing `$result.Containers` guard (7-case differential harness under
  StrictMode 3.0 shows identical annotation and summary output). All other audit lib,
  checks, catalog, and test-infra files reviewed clean.

## [0.11.11]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** Removed zero-information
  comments (section markers restating adjacent code) in the orchestrator, several checks,
  and lib helpers, and dropped stale comment references to files that do not exist in this
  repository (`.claude/rules/powershell/testing.md`, `powershell/conventions.md`,
  `tools/shared/pester/`), keeping the substantive rationale in place. No behavior change.

## [0.11.10]

### Fixed

- **`Get-GpuDriverInfo` asks `nvidia-smi` for the fields it meant to ask for.** The query and
  format flags were written bare with a space after each comma
  (`--query-gpu=name, driver_version`), which PowerShell's argument-mode comma operator turns
  into an array that spreads into four separate argv entries. `nvidia-smi` rejected them
  (`Option driver_version is not recognized`, exit 2), so the NVIDIA branch silently produced
  nothing on real hardware while the suite's argument-agnostic mocks stayed green. Both flags
  are now single quoted tokens, and the suite gained a shadowing `nvidia-smi` stub that
  captures and asserts the exact argument vector.
- **`approved_by` records one backslash between host and user, not two.** The TODO.md migration
  built the identity as `"$env:COMPUTERNAME\\$env:USERNAME"`; PowerShell double-quoted strings
  do not treat `\` as an escape, so every migrated approval persisted a literal `HOST\\user`.
  The field is free-form audit metadata (`catalog/schemas/approvals.schema.json`) and no code
  path compares it, because `Test-ApprovalGranted` reads only `approved`. Previously persisted
  values need no migration; the one-shot TODO.md path writes only when `approvals.json` is
  absent, which further bounds the reach.

## [0.11.9]

### Changed

- **The orphaned shared references are reachable from the audit README.** The maintainer README
  gained pointers to `references/shared/correlation-rules.md` (how the orchestrator applies
  correlation rules) and `references/shared/testing.md` (Pester test conventions). Purely
  additive. Progressive-disclosure audit, orphan-spoke treatment.

## [0.11.8]

### Added

- **The audit skill's directory carries a nested `AGENTS.md` with its `CLAUDE.md` shim.** Three
  contributor conventions from the human-only skill README (semantics-vs-implementation layout,
  dual-invocation script contract, stateless-checks invariant) now load for Claude on any read
  under `skills/audit/`, as pointers back to the README rather than copies. Applied from an
  instruction-placement audit (findings IP-005 through IP-007); the README remains the single
  source of truth.

## [0.11.7]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.11.6]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Tests`, a section
  about the plugin's own Pester suite. The generated table itself is unchanged; only its placement
  moved. Docs-hygiene sweep, L8-write-for-humans.

## [0.11.5]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.11.4]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Checks:
  `Test-EnvironmentHealth.ps1` loses four unreachable INFO-upgrade arms, a duplicated
  infoBits append, and a dead initializer; one emitted notes string aligns its em dash to
  the repo's `--` idiom (a conscious output-byte deviation; a repo-wide census found no
  consumer pinning the old bytes). Lib: four comment-only corrections
  (`ConvertTo-TopMetrics`, `Get-RunDelta`, `Invoke-AllowlistedWeb`,
  `New-InvalidCatalogEntryResult` plus `Assert-CatalogEntry`), proven token-stream-identical
  outside comments. Tests: dead `-Human` branches removed from two suites' local helpers,
  provably-unreachable pad/trim branches and write-only script-scope variables dropped from
  the environment-health suite, a stale helper comment fixed, mock/fixture factories
  introduced in the KEV-cache and finding-correlation suites (mutation probes confirm the
  folded assertions still discriminate), a single-use splat inlined, and 14 repeated
  Should-Contain lines folded into a canonical-field loop. All Linux-runnable Pester suites
  green at baseline counts; Windows-only suites reported unrunnable rather than passing;
  every change independently refutation-verified.

## [0.11.3]

### Changed

- **Instruction-surface de-slop (#2891, machine-health cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.11.2]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.11.1]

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

## [0.11.0]

### Added

- **`environment-health` detect-only Windows check (#2866).** Eighteenth catalog check.
  Reads persisted User (`HKCU:\Environment`) and Machine environment values and emits
  mechanical shapes only: `DISABLE_AUTOUPDATER`, missing PATH directories, duplicate
  PATH entries, shadowed executables (WARN when the winner is a lower-precedence scope
  than User), User Path stored as `REG_SZ` rather than `REG_EXPAND_SZ`, User Path
  length against the 2047-character legacy-editor ceiling (WARN at 1800, CRIT at 2047),
  and credential-pattern variable **names** (`*_TOKEN`, `*_API_KEY`, `*_SECRET`,
  `*_PASSWORD`) with scope only. Credential values are never read. Missing-dir
  and scope checks expand `%VAR%` tokens; `user_path_length` still measures the
  unexpanded stored string. The check is trend-tracked as `user_path_length` but
  is not in the generic upward-worsens upgrade list (composite WARN causes).
  No remediation entry. Registry writes remain unauthorized. Rubric:
  `references/windows/check-catalog.md` § 18.

## [0.10.6]

### Changed

- **Explicit `disable-model-invocation` on `audit` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.10.5]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.10.4]

### Changed

- **`skills/audit/TODO.md` is now a pointer, not a policy summary.** A repo-wide derivability audit
  (#2695) spot-tested it: every claim it made was reproducible from
  `references/shared/approvals.md`, `references/windows/remediation-policy.md`, and the approvals
  schema. Its denylist summary had also already drifted (missing rationale and the BITS
  precondition). The file keeps the no-state banner and points at those two sources instead of
  restating them. The `scripts/linux|macos/NOT_IMPLEMENTED.md` placeholders were audited too and
  deliberately kept: they own the removal criterion (all eight seeded checks ported or explicitly
  not-applicable) that no code states.

## [0.10.3]

### Changed

- **`audit`'s Windows check catalog no longer path-cites `disk-hygiene`'s private safety model.**
  The live-scratchpad caveat is stated as an attribute of `disk-hygiene:clean`'s safety model in
  prose (encapsulation audit, Path B).
- **Test runner gains a public entry surface (#2702).** `skills/audit/scripts/run-tests.ps1` is a
  thin pass-through wrapper over the private Pester runner in `tests/`; the README invokes the
  wrapper, closing the encapsulation hit at that cite.

## [0.10.2]

### Fixed

- **Invalid catalog entries now surface as UNKNOWN findings, not silent run-log skips
  (#2575).** When `Assert-CatalogEntry` rejected an entry, the orchestrator continued
  (correct for availability) but only wrote `catalog_entry_invalid skip …` to the run
  log, so `latest.json`, severity counts, the rendered report, and the run delta showed
  nothing. A registered check with a typo (the field case: `chezmoi-drift` declaring a
  category outside the enum) was indistinguishable from a check that was never
  registered. Each rejected entry now synthesizes a schema-valid `UNKNOWN` CheckResult
  (`ran_successfully: false`, error = the assertion message) via
  `New-InvalidCatalogEntryResult` and feeds the normal reporting path. Id stays the
  entry's kebab-valid `id` when present, else a collision-checked
  `invalid-catalog-entry-<index>` fallback (against catalog / already-emitted result
  ids); category stays the declared value when legal, else `reliability`. Id-less
  overlay rows in `checks.local.jsonc` are retained through `Merge-CatalogOverlay` so
  they reach the same reporting path. The category vocabulary parity guard covers this
  helper as a fifth copy alongside the two schemas and two validators.

## [0.10.1]

### Fixed

- **NOT_IMPLEMENTED scaffold docs use a legal check category (#2576).** Linux/macOS
  `NOT_IMPLEMENTED.md` instructed `category: "platform"`, which is outside the
  check-result schema enum and would be rejected by `Assert-CheckResult`. Both
  docs now use `reliability`.

## [0.10.0]

### Added

- **`config` check category: a home for declared-configuration drift checks.** The category
  vocabulary (`drivers`, `network`, `power`, `reliability`, `security`, `services`, `storage`,
  `updates`) named machine subsystems and had no member for checks that compare declared
  configuration, such as dotfiles, curated package manifests, and infrastructure-as-code, against
  live machine state. The first real overlay check of that shape (`chezmoi-drift`,
  melodic-software/dotfiles) shipped as `"category": "config"`, which `Assert-CatalogEntry`
  rejected; the orchestrator skipped the entry with only a run-log line, so the check silently
  never ran, and the interim fix mislabeled it `reliability`, a vocabulary for crash and
  stability telemetry, not configuration integrity. `config` is now a legal value in all four
  places the vocabulary lives: `catalog/schemas/checks.schema.json`,
  `catalog/schemas/check-result.schema.json`, `Assert-CatalogEntry`, and `Assert-CheckResult`.
  A new parity test pins the four copies together so a category added to a schema but not a
  validator (or vice versa) fails the suite instead of silently disabling checks.

## [0.9.1]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.9.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.8.1]

### Fixed

- **Finding-section template no longer renders as live markdown.** The example block in
  `report-template.md` nested a ` ```powershell ` fence inside a same-width ` ```markdown ` fence, so
  the inner closer ended the outer block early: `**Suggested action:**` rendered as real markdown and
  the trailing fence swallowed the rest of the file. The outer fence is now four backticks.

### Changed

- **Self-modification docs now target the state root and `approvals.json`.** `discovery-guide.md` and
  `remediation-philosophy.md` described the retired checkbox-in-`TODO.md` approval model and told the
  skill to write new checks and deprecations into the shipped catalog inside the plugin install
  directory. Both now route proposals to `<StateBase>/TODO.md`, approvals to
  `<StateBase>/state/approvals.json` via `/machine-health:setup`, and catalog edits to the machine-local
  overlay.
- **Setup validates against the real schema artifacts** (`catalog/schemas/checks.schema.json`,
  `approvals.schema.json`) instead of the prose reference docs, and no longer calls a config write a
  "remediation". That term stays reserved for the audit skill's approval-gated OS actions.
- **Reference corrections and rationale.** The severity rubric lists a healthy battery as `OK` (matching
  `Test-Battery.ps1`) and its `UNKNOWN` timeout row now covers a check's own narrower budget; the
  Windows catalog records Kernel-Power 41 as `CRIT`, states the passive-AV re-bucketing levels
  explicitly, and explains why the temp-root walk stops at 60s. Guardrails, the approval-contract
  references, and the `NOT_IMPLEMENTED` stubs carry their reasons or point at the file that owns them.

## [0.8.0]

### Added

- **`claude-temp-root` check: detection for Claude Code's unpruned temp root (#1637).** The tree
  under `%TEMP%\claude` accumulates a per-session scratchpad and task-output directory and nothing
  reclaims them. Measured on the reporting machine: **7.88 GB across 377 session directories in 45
  project keys, 42,042 files, oldest 13 days**, with 6.47 GB of that in the 66 sessions already 8+
  days old, so the growth is retention, not working set. The contrast surface is
  `$CLAUDE_JOB_DIR/tmp`, which has a documented cleanup owner and stays negligible. Detection had no
  owner: `disk-hygiene:clean` owns removal but is `disable-model-invocation: true`, so it never
  notices growth on its own.

  The check reports total size, file count, session-directory count, project-key count, largest
  session, and oldest-session age, and routes removal to `disk-hygiene:clean` in
  `detail.remediation_route`. `machine-health` deletes nothing. Root resolution honors
  `CLAUDE_CODE_TMPDIR` (probing the `claude` subdirectory Claude Code creates beneath it, never the
  bare base), then `%TEMP%\claude`, then `%LOCALAPPDATA%\Temp\claude`, recording the winner in
  `detail.root_source` and normalizing an 8.3 short name to its long form. An absent root exits
  quietly at `OK` per the not-applicable rule, never `UNKNOWN`.

  Severity caps at `WARN` (≥5 GB, or an oldest session ≥14 days), matching `container-disk-usage`.
  The rubric reserves `CRIT` for imminent-failure and security conditions, and this tree is
  reclaimable cache. Sustained growth still reaches `CRIT` through the orchestrator's trend upgrade,
  which now tracks `total_gb` for this check. The age arm is independent of size because a small tree
  whose oldest entry never goes away is the unpruned-growth signal itself.

  The walk enforces its 60-second budget *during* traversal, not only between session directories.
  An explicit queue replaces `Get-ChildItem -Recurse`, which blocks until a whole subtree is
  enumerated. One session directory holding tens of thousands of files could outlast the budget on
  its own and reach the orchestrator's 90-second kill, which emits nothing at all and so loses the
  partial figures the budget exists to preserve. Reparse points are skipped rather than followed,
  matching what `-Recurse` does without `-FollowSymlink`: a junction under the temp root would
  otherwise count content living elsewhere and could cycle forever.

  An incomplete walk never reports a threshold verdict. A walk comes back incomplete two ways,
  budget exhaustion and an unreadable path, and both now yield `UNKNOWN` with
  `ran_successfully = false`, partial detail still attached so the human sees the measured floor. Previously an unreadable path only
  added a note, so an inaccessible multi-gigabyte session could be reported as `OK` from a lower
  bound. `ran_successfully = false` is also what keeps the run out of `checks_ran`, and so keeps an
  undercounted `total_gb` from being adopted as a trend baseline.

  Windows only. `scripts/macos/` and `scripts/linux/` remain `NOT_IMPLEMENTED`, so those hosts report
  `UNKNOWN` wholesale as before; `references/windows/check-catalog.md#17-claude-code-temp-root`
  records how a POSIX port derives the root.

### Fixed

- **Trend baselines no longer come from runs in which the check did not succeed (#1637).** A failed
  or partial run still persists whatever it measured into `top_metrics`, deliberately, so the
  history line records the floor. But `Invoke-TrendAnalysis` selected the newest such value with no
  regard for `checks_ran`. Because those figures are lower bounds, the next *complete* run read the
  merely-recovered difference as growth and could upgrade its `WARN` to `CRIT` on nothing. Baseline
  selection now reuses `checks_ran`, already the repo's authority for "this check produced a usable
  result" and already read that way by `Get-CheckLastRun`. This applies to every check, not only
  `claude-temp-root`. The engine's own header also described a revert-downgrade that was never
  built; it now states that severity only ever moves up.

## [0.7.1]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.7.0]

### Fixed

- **The hardcoded `$HOME/.claude/plugins/data/machine-health` fallback is removed from both the
  `setup` and `audit` skills.** The fallback was not a safe default. It was a second, wrong state
  root. The directory under `~/.claude/plugins/data/` is named for the plugin's *install identity*
  (`machine-health-<marketplace>`, or `machine-health-inline` for a `--plugin-dir` session), so the
  guessed path never names the directory the plugin actually uses. Observed on a real machine: the
  catalog overlay and a registered custom check sat under `machine-health/` while the audit's
  `state/` and `logs/` sat under `machine-health-melodic-software/`, a split in which the
  operator's disabled checks silently stopped taking effect and each half looked complete to
  whatever wrote it. The defect was confined to the two skills' prose. The orchestrator script's
  own ladder (`-StateBase`, else `CLAUDE_PLUGIN_DATA`, else `-OutputBase`) never named the bad path
  and is unchanged. The two skills now diverge according to what each actually does: `setup` reads
  and writes the overlay directly and has no further rung, so it FAILs at `check` step 1 and writes
  nothing when the token does not expand. With the root unresolved, "absent overlay" and
  "unreadable overlay" are the same observation and "shipped defaults in effect" would assert more
  than the evidence supports; `audit` passes `-StateBase <report-root>` explicitly instead and
  reports that the plugin-specific root could not be resolved. Falling through to the orchestrator's
  environment ladder is what `audit` must not do: a skill-invoked tool subprocess inherits whichever
  plugin's `CLAUDE_PLUGIN_DATA` its parent already carried, so the ladder can silently land this
  plugin's `state/`, `logs/`, and catalog overlay inside an unrelated plugin's directory. Colocating
  state with the reports is wrong-but-visible; the inherited variable is wrong-and-silent.
- **The `audit` skill no longer cites a repository-level document.** Its warning about the inherited
  `CLAUDE_PLUGIN_DATA` pointed at `docs/extensibility-contract-smoke-tests.md`, a path absent from
  the isolated plugin cache this skill runs from. There the link resolves against the *consuming*
  repository and is normally missing, or worse names an unrelated consumer file. The mechanism is
  now stated where the reader needs it, with no pointer that cannot be followed.
- **The README no longer states that `${CLAUDE_PLUGIN_DATA}` resolves to
  `~/.claude/plugins/data/machine-health`.** It does not, for any installed or inline plugin. The
  migration step that told operators to move `state/` there was directing them into the wrong
  directory; it now describes how the directory is named and routes to `/machine-health:setup check`
  to print the resolved path.

### Added

- **`check` reports a split state root.** Because an earlier version wrote the hardcoded path, the
  check probes that legacy path and any `machine-health-*` sibling of the resolved root, names what
  each holds, and states that only the resolved root is read. Consolidating is left to the operator.
  The stray directory holds their data, and this skill neither relocates nor removes files.

## [0.6.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.6.0]

### Changed

- **`/machine-health:setup` adopts the uniform setup contract** (fleet conformance wave). The skill
  now splits into a read-only `check` action (default) that reports the effective catalog overlay,
  remediation approvals, and pending proposals against the shipped catalog, and an `apply` action
  that writes the machine-local overlay and approvals. `check` treats an absent overlay or approvals
  file as INFO (the shipped zero-config default) and FAILs only a configured-but-broken
  overlay/approvals (malformed, targeting an unknown check or remediation, or a custom-check
  `script` that is missing). The previous interactive interview (walk proposals, tune the catalog,
  register custom checks, seed approvals) becomes `apply`'s interview path, run when no write
  arguments are supplied in an interactive session; `apply disable=<id>` / `deprecate=<id>` /
  `demote=<id>` / `approve=<id>` now apply those changes non-interactively. Custom-check registration
  stays interactive (it authors a script). Remediation approvals remain an explicit user decision.

## [0.5.0]

### Changed

- **Breaking:** renamed the `check` skill → `audit`. Update any `/machine-health:check`
  invocations to `/machine-health:audit`; the plugin ID (`machine-health`) is unchanged, only the
  skill's leaf name moved. Rationale: the skill emits a findings report rather than a pass/fail
  gate, and the marketplace naming grammar reserves `check` for deterministic gates and `audit` for
  read-only reports.

## [0.4.0]

### Changed

- Renamed the `machine-health` skill → `check`. Update any `/machine-health:machine-health`
  invocations to `/machine-health:check`; the plugin ID (`machine-health`) is unchanged, only the
  skill's leaf name moved.

## [0.2.0]

Behavior fixes from the publish-PR review, plus cadence-aware check selection. Addresses the
findings triaged during publish as pre-existing behavior or deferred implementation.

### Added

- **Cadence-aware check selection.** A `weekly` run now defers a `cadence: monthly` check that
  ran within the last ~4 weeks, using a per-check last-run signal (`checks_ran`, a new field on
  each `state/history.jsonl` line). `on-demand` and `first-run` still run every enabled check.
  Monthly demotions in the catalog overlay are no longer advisory-only. The report's delta line
  discloses how many checks were cadence-deferred, so a total-count drop from a skip is not
  misread as a health change. `checks_ran` records a check only when it produced a *successful*
  result (a timeout, invalid output, or `ran_successfully=false` result is not counted, so a
  monthly check that failed is retried next run rather than deferred). The history tail read for
  cadence is deep enough that frequent reruns inside the interval do not push a monthly check's
  last run out of view.
- **Degraded Windows Update enumeration surfaces as INFO.** When PSWindowsUpdate is present but
  `Get-WUList` fails, the check reports INFO with `detail.update_enum_degraded = true` instead of
  a misleading OK "no pending updates" (the enumeration genuinely failed), and leaves
  `pending_update_count` null (not 0) so the failure is not persisted into the update trend.

### Fixed

- **Event-log window.** `event-log-errors` now filters the 7-day window and severity inside the
  `Get-WinEvent` query (`StartTime` + numeric `Level` 1,2) instead of reading the newest 500
  records then filtering. In-window errors older than the 500th-newest record are no longer
  dropped on busy hosts, and the numeric level is locale-independent (was localized
  `LevelDisplayName`). The no-match error (the normal path for a healthy host) is detected by
  its locale-independent error id, so a healthy non-English host reports OK, not UNKNOWN.
- **Disk trend never fired.** `disk-space` now emits a scalar worst-volume `used_pct` at the top
  level of `detail` so the history flattener persists it; disk trend deltas and escalation now work.
- **Trend object matched no schema.** `Invoke-TrendAnalysis` now emits `{ last_run, delta,
  adjusted_from }` (was a non-schema `last_severity`), matching `check-result.schema.json`
  (`additionalProperties: false`). `Assert-CheckResult` now enforces the trend sub-shape so future
  drift fails loudly. `trend.last_run` is the per-check last run, normalized to ISO 8601.
- **Battery capacity analysis never ran.** The dispatcher now passes a run-scoped `-ReportPath` to
  the battery check, so `powercfg /batteryreport` runs and wear/capacity are analyzed.
- **CISA KEV fetch escaped the egress audit.** The winget check now forwards the run `-LogPath` to
  `Get-CisaKevCache`, and the KEV fetch's egress line uses the canonical single-timestamp format
  that `Read-EgressLog` parses, so the CISA fetch now appears in `urls_called`.
- **PowerShell version docs.** Reconciled the docs to the real PowerShell 7.4+ requirement
  (`#Requires -Version 7.4`, 7.x-only syntax throughout) and removed the unreachable "degrade to
  5.1" claim and dead soft-degrade branch. The skill does not run on Windows PowerShell 5.1.
- **Per-run report filenames.** Reports are written to `reports/health-<UTC-timestamp>.md` (one
  file per run, millisecond precision) so a same-day rerun, even a same-second one, no longer
  overwrites the earlier report.

## [0.1.0]

- Initial release: Windows workstation health audit (16 checks across storage, security, updates,
  reliability, power, network, drivers), versioned catalog with machine-local overlay, trend-aware
  severity, CISA KEV correlation, approval-gated remediations, and dated markdown reports.
  macOS/Linux scaffolded (report UNKNOWN and stop).
