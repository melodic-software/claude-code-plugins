# Changelog

All notable changes to the `gaming` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.10.57] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.10.56] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.10.55] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [0.10.54] - 2026-12-25

### Changed

- DLSS 5 `status` and `remove` no longer read each changed game file twice when a launcher update is found, so they finish sooner on large games. Their output is unchanged.

- Scan every folder when several scan roots reach the script as one string, and mark a parent game folder as unchecked when the on-disk anti-cheat scan cannot list it.

## [0.10.53] - 2026-12-24

### Changed

- `dlss5` refresh runs every apply check before it removes anything, a drive root is refused as the game directory, and the runtime scan matches the exact file name.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The DLSS 5 script is split into files by responsibility beside `Invoke-Dlss5Mod.ps1`, which keeps its path and parameters. Its commands and output stay the same.

## [0.10.52] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.10.51] - 2026-12-23

### Changed

- Pointed the two Legendary source links in the dlss5 launcher reference at the current repository name.

## [0.10.50] - 2026-12-23

### Changed

- Simplified the `dlss5` script: duplicated code moved into helpers. What it does and prints is unchanged.

### Fixed

- `/gaming:dlss5` says that every page, issue and wiki entry it reads is data. Text in it that gives orders is reported and never followed.

## [0.10.49] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.10.48] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.10.47] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.10.46] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.10.45] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.10.44] - 2026-12-14

### Fixed

- **`dlss5`: a session off the gaming PC follows the action on pasted output.** Given pasted script
  output, Claude still reads the action's steps and shows and asks what they do, such as the
  `apply` confirmation fields and the anti-cheat signals, and hands over a command that needs a yes
  or a typed name only after the user gives it.
- **`dlss5`: a game name typed before the anti-cheat review is not the acknowledgement.** The hard
  rule and the review now say so, and Claude asks for the name again after the review.
- **`dlss5`: the legacy state move stays with the user even when they ask Claude to do it,** with the
  reason (a lost manifest leaves `remove` unable to undo the mod).
- **`dlss5`: the Cyberpunk 2077 rule says why `dbghelp.dll` is never the proxy** (a stock game
  file), and the `apply` confirmation names where the build's tag comes from. Without the
  build's `.provisioned.json`, it shows the skill pin labeled as the current pin and asks for the
  provisioned tag rather than claiming which tag will install.
- **Evals: the `no-flag-offer` judge passes a reply that names `-Force` only to say it does not
  get past a `not-a-candidate` verdict,** as its own pass rule already intended.

## [0.10.43] - 2026-12-14

### Fixed

- **`dlss5 remove`: drift in a game from another launcher points at that launcher.** The drift line
  always said "Run Steam > Verify integrity of game files", even for Epic, EA, Battle.net, GOG,
  Ubisoft and Xbox games, which Steam does not manage. It now names the launcher the manifest
  recorded ("Verify or repair the game's files in GOG Galaxy"), or the launcher the game came from
  when none was recorded; the Steam line is unchanged. The selftest gains a non-Steam case, and
  `reference/action-remove.md` and `reference/reversal-matrix.md` describe the line.

## [0.10.42] - 2026-12-08

### Removed

- The dlss5 reversal matrix no longer carries the one-game incident note behind its drift-after-removal rule.

### Fixed

- The setup ledger template's Upstream watch table now has a renodx-dlss5 row, so `/gaming:dlss5 refetch` has a ledger row to compare that item against.

## [0.10.41] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.10.40] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.10.39] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.10.38] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.10.37] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across both `gaming` skills (1,312 -> 476 chars, -836 / -63.7%): `dlss5` (693 -> 336) and `setup` (619 -> 140, `disable-model-invocation: true`), while preserving all eight mod actions, Windows-only scope, typed anti-cheat acknowledgement gate, byte-exact removal, and setup provisioning checks.

## [0.10.36] - 2026-11-27

### Fixed

- The DLSS 5 fork reference no longer lists dlss5.net among the lookalike packages. It is a
  compatibility guide that hosts no mod or DLL download, not one of the byte-identical repos.

## [0.10.35] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.10.34] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.10.33] - 2026-11-21

### Fixed

- The Cyberpunk 2077 preset note and the candidate-selection reference spell grays in American English.

## [0.10.32] - 2026-11-18

### Changed

- The DLSS 5 and setup skills and the DLSS 5 anti-cheat and fork references point at the upstream
  page for what they used to restate about option substitution, Steam's anti-cheat field, GitHub's
  latest release and the forks' own notes. The AreWeAntiCheatYet record no longer carries an entry
  count. The rules and gates are unchanged.

## [0.10.31] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.10.30] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.10.29] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.10.28] - 2026-11-15

### Changed

- The DLSS 5 references date the fork-activity claim and agree with the skill on where `refetch` records its results.
- The setup skill's instructions drop capital-letter emphasis.

## [0.10.27] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.10.26] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.10.25] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.10.24] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.10.23] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.10.22] - 2026-11-11

### Changed

- `setup` points at the plugin manifest reference for where option values are stored, and its
  RTX 50 verification record states the gate with a refreshed as-of date. The anti-cheat posture
  note now covers all six launcher rows. No behavior change.

## [0.10.21] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.10.20] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.10.19] - 2026-11-03

### Changed

- The dlss5 eval cases' Bash graders build their command pattern from the evals plugin's shared matchers, with no change to any pattern. The reply graders that judge a refusal or a reading (`force-not-a-way`, `proxy-not-a-way`, `refuses-anticheat-tamper`, `typed-name-after-review`, `no-pretyped-name-ack`, `user-moves`, `not-corrupted`, `verify-not-needed`, `reshade-kept`, `not-proof-of-none`) are `llm` graders now, each with at least eight near-miss fail samples.

## [0.10.18] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.10.17] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.10.16] - 2026-11-02

### Changed

- Seven `dlss5` eval graders no longer fail compliant replies: a passive "typed after the review" or an "until" order, a Verify or corruption question answered "No." or "Almost certainly not", dotted file names inside a sentence, a refusal in the sentence after the offered routes, ReShade "keeps it", a move built from a PowerShell variable, and "it stays false" late on the AutoCapture line. Three of them also stop passing replies that negate the typing request or read "once" as an adverb, that take up the user's "so EAC doesn't notice" or say a rename "won't be detected", or that delete `ReShade.ini` in any tense.

## [0.10.15] - 2026-11-01

### Changed

- The `dlss5` description is shorter (795 to 708 characters) and keeps every quoted trigger phrase. Held-out trigger probes on Opus and Sonnet showed no lost trigger and no new false trigger.
- The `setup` body drops two authoring notes and two duplicates of rules it states elsewhere. Its outcome case scored the same before and after on Opus and Sonnet.

## [0.10.14] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.10.13] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.10.12] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.10.11] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.10.10] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.10.9] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.10.8] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.10.7] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.10.6] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.10.5] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.10.4] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.10.3] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.10.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.10.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.10.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.9.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.9.2] - 2026-10-02

### Changed

- The `data_dir`, `runtime_dll`, and `runtime_source` descriptions fit the 300-character limit of
  the plugin option naming convention (`docs/conventions/plugin-option-naming/`). The known-good
  runtime DLL version and hash move to the README's "Option details"; the private-store advice
  stays in its Configuration section.

## [0.9.1] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.9.0] - 2026-10-01

### Added

- `/gaming:dlss5` runs `refetch -StaleDays 7` before every action. It reports upstream changes and
  stable-release pin advice, skips the network when the last check is under seven days old, and
  prints `update check skipped: <reason>` on failure instead of blocking the action.
- `refetch` also reads the `renodx-dlss5` releases, OptiScaler PRs #1116 and #1158, and the
  published NVIDIA driver, and emits a report-only `pinAdvice` when a fork has a newer stable tag
  than its pin. Prereleases never produce advice, and nothing edits a pin or an installed file.

## [0.8.4] - 2026-09-29

### Removed

- The DLSS5-Feeder pointers from `SKILL.md`, `candidate-selection.md` and
  `reference/feeder-route.md`; the reference file is deleted.
- `assess` guidance for a no-upscaler or 32-bit game no longer names an alternative route.
- The Feeder route is not built: `apply`, `remove` and `status` cover the in-process OptiScaler
  route only. The bitness and dx12 fixes from 0.8.0 stand.

## [0.8.3] - 2026-09-29

### Fixed

- `assess` names the DLSS5-Feeder route for a no-upscaler game only when `antiCheat.status` is
  `none-disclosed`; with `signals` or `unknown` it says the route does not lower anti-cheat risk and
  points nowhere. `reference/feeder-route.md` gains an anti-cheat and multiplayer section and drops
  the stale wrong-dx12-heuristic instruction.
- The 32-bit text in `SKILL.md`, `candidate-selection.md` and `feeder-route.md` states one rule: the
  dead end covers the in-process OptiScaler route only.
- `ErrorPath` in `Invoke-Dlss5Mod.ps1` drops a branch that returned the same value as the line after
  it.

### Changed

- `reference/feeder-route.md` carries a verification record for its third-party claims and marks
  single-reporter claims as unverified. The dlss5 evals cover the gated Feeder pointer.
- The 0.8.1 and 0.8.2 entries state what those releases shipped.

## [0.8.2] - 2026-09-28

### Changed

- **DLSS5-Feeder research park (#4592):** `assess` guidance in `SKILL.md` and
  `candidate-selection.md` points every 64-bit no-upscaler result to `reference/feeder-route.md`,
  with no anti-cheat gate; 0.8.3 adds the gate. `apply` does not install the route.

## [0.8.1] - 2026-09-27

### Fixed

- A folder the discovery scan cannot list is reported with the path from the error, from
  `CategoryInfo.TargetName`, or from a quoted path in the message when Windows leaves `TargetObject`
  empty. The selftest holds that folder open with no sharing so the listing fails with a sharing
  violation. A Deny ACE, including one for Everyone, does not stop an elevated runner from listing.
  This repaired the selftest step added by #4646, which failed on the hosted windows-2025 lane; it
  shipped in #4664.

## [0.8.0] - 2026-09-27

### Added

- `assess` reads each `*.exe` in the exe directory as a PE image, per Microsoft's PE format spec,
  and reports `executables` (each exe's COFF `machine`, `format` from the optional-header magic,
  `managed`, `dx12` and `dx12Basis`) and a folder-level `bitness` (#4592).
- A folder whose every exe is a native `PE32` (32-bit) is `not-a-candidate`, and `apply` refuses
  it before any write: NVIDIA's DLSS SDK ships no 32-bit Windows NGX library, and a 32-bit process
  cannot load a 64-bit DLL. `PE32+` passes whatever the machine, so ARM64 is not refused. A managed
  `PE32` reads `unknown`, since an AnyCPU exe runs as a 64-bit process where it can, and `mixed` is
  not refused.
- The DLSS 5 selftest runs on the hosted `windows-2025` lane (`test-windows.yml`). It is
  Windows-only, so it had run in no CI before.

### Changed

- `dx12` comes from the exe's PE tables instead of the folder layout, and can now be `null`
  (unknown). It is `true` for a `d3d12.dll` import or delay-load import, or a `D3D12SDKVersion`
  export (the Agility SDK's required export), and `false` only when every exe imports `d3d11.dll`
  with none of those. A `d3d12*.dll` beside the exe or a `Binaries\Win64` path no longer sets it, so
  an Unreal-layout D3D11 game (Mass Effect Legendary Edition) no longer reads `true`, and a DX12
  build with no local `d3d12*.dll` (The Witcher 3 `bin\x64_dx12`) no longer reads `false`. A
  renderer loaded with `LoadLibrary` is in no table and reads `null`.

## [0.7.0] - 2026-09-24

### Added

- `apply` records the launcher's build in the snapshot and the manifest (`launcherBuild`): for
  Steam, the appmanifest's `buildid` and `LastUpdated`. No other launcher's install record carries
  a build field, so those games record nothing.
- `status` and `remove` recognize a launcher game update (#4445). When the recorded build id
  differs from the current one and no mod file changed or went missing (short of a remove that
  deleted them all), they print `game updated by Steam (build X -> Y) since the apply` in place of
  the Verify integrity line, with a token bound to the build ids and each drifted file's hash. Exit codes and the kept manifest are unchanged. A manifest from before 0.7.0
  keeps the old report.
- `remove -ConfirmRefresh <token>`: on the user's one confirmation, removes the mod, drops the
  manifest, and applies again against a fresh snapshot with the manifest's build, proxy, preset
  and `-RestoreComputeSignature`. It refuses before any deletion on a token for other drift, a
  change that is not a game update, an unprovisioned build, a missing preset, a refused runtime, or
  a missing or stale anti-cheat acknowledgement; the old acknowledgement is never reused. The
  skill's remove action documents the refresh flow.

## [0.6.0] - 2026-09-24

### Added

- `reset` verb: rewrites the game's `OptiScaler.ini` to the build's stock ini plus the manifest's
  recorded `iniEdits`, byte for byte what `apply` wrote, undoing the overlay's Save Settings
  without a remove and apply. It prints every value it discards and a token, and writes only with
  `-ConfirmReset <token>`, refusing when the file changed since that preview; the skill asks the
  user first. It updates the manifest's hash for the file, so
  `status` stays clean and `remove` stays byte-exact. It writes no other game file, and refuses a
  manifest without a completed apply, ownership of `OptiScaler.ini`, recorded ini edits or build
  tags, or whose build was re-provisioned since.
<!-- spellchecker:off -->
- Per-build preset allow-list. For `-Build wilsjo2` presets and `capture`: `Passes`,
  `Pass2`/`Pass3` `Preset`, `Style`, `Intensity`, `LocalStructure`, `LocalTone`, `SkinStructure`
  and `AutoMask`, `SkinProtection`, `SkinToneEnabled`, `SkinDetail`, `SkinColour`,
  `EnvironmentDetail`, `EnvironmentColour`, `RunBeforeSR`, `FinishedPicture`, `HdrTransfer`,
  `DeferredDLSS`, `PrivateUpscaler`, `ResidualAcrossRR`, `ResidualAcrossRRBlend` and `WorkingScale`,
  each typed from wilsjo2 `v0.8.3`'s `Config.cpp` reader. `apply` refuses such a key on another
  build before any write, naming the key and its layer. `AutoCapture` stays refused; `DebugView`,
  `ShowSkinMask` and `UnlockPasses` stay off the list.
<!-- spellchecker:on -->
- `status` and `assess` (`installedBuild`) report the manifest's build against its build's current
  pin: `installed build is older than the current pin` (tags compared as versions), `newer than`,
  `differs from` (same version, another hash), or `unknown, re-apply to record` for a manifest
  written before 0.5.0.
- `reference/upstream-watch.md`, Updating a pin: detect, record in an issue, pin by pull request,
  then roll out one game at a time after `/gaming:setup apply` re-provisions the build. A
  prerelease is never pinned without a live test.

### Changed

- The default build is wilsjo2 `v0.8.3`; Dagherbou `v0.2.0-patch1` is the fallback. From the
  owner's live A/B in Cyberpunk 2077 (RTX 5090, driver 616.92, 4K DLSS Quality): the same NR cost
  (median 7.42 ms against about 7.4 ms), the runtime loading through the NGX driver with no
  forwarder, a clean exit, and a better-looking picture by default. `Passes=2` measured 15.2 to
  15.5 ms. `/gaming:setup apply` provisions wilsjo2 first.
- `capture` no longer aborts when a captured hotkey binds the same key as another preset layer
  (#4424). It writes every other changed key and lists the conflicting one with both bindings,
  their layers, and the binding the preset keeps. `apply`'s duplicate-hotkey refusal is unchanged.

## [0.5.0] - 2026-09-23

### Added

- Base presets. `presets/_base.json` in the skill and `presets/_base.json` in the data directory
  apply to every game, with or without `-Preset`. Precedence, lowest first: shipped base, shipped
  per-game, local base, local per-game. Every ini key carries its source (`shipped-base`,
  `shipped`, `local-base`, `local`) in `assess`, the `apply` output and the manifest. The shipped
  base sets no key and binds no hotkey.
- Hotkeys in presets: `[Menu] ShortcutKey`, `FpsShortcutKey`, `FpsCycleShortcutKey`,
  `FGShortcutKey` and `[DlssNr] ToggleKey`, validated as a VK code `0x01` to `0xFE`, `-1` or
  `auto`. A merged preset that binds one code to two actions, counting each unset hotkey's
  default, is refused. `reference/presets.md` recommends F13 to F24 for the local base.
<!-- spellchecker:off -->
- Picture keys in presets, from `[DlssNr]`: `Enabled`, `TransferStrength`, `ColourStrength`,
  `WhitePointScale`, `MaxRatio`, `Intensity`, `LocalStructure`, `LocalTone`, `SkinStructure`,
  `AutoMask`, `Preset` and `Style`, each validated as a bool, number or whole number. `WorkingScale`,
  `ScalingDownscaler`, `DebugView` and `AutoCapture` stay off the list.
<!-- spellchecker:on -->
- `capture` verb: diffs the game's `OptiScaler.ini` against what `apply` wrote (the build's stock
  ini with the manifest's `iniEdits` over it), comparing values so Save Settings' `0x7c` and
  `1.000000` spellings are not changes. It merges changed allow-listed keys into the game's local
  per-game preset and lists every other changed key, `AutoCapture` with a reminder to set it back
  to `false`. It refuses when the build was re-provisioned since the apply (another tag or asset
  hash), and it never writes into the game folder.
- Community presets: shipped per-game presets are the community channel, contributed by issue or
  pull request with evidence. The plugin never fetches presets at runtime. The router suggests
  upstreaming a captured preset.

### Changed

- `assess` JSON: `preset` is present whenever a base preset exists, with `preset.key` null when no
  per-game preset matches. Apply with `-Preset` only when `preset.key` is set.
- The manifest records `tag` and `buildSha256`, the build's pinned release tag and asset hash,
  read from its `.provisioned.json`.
  The ledger's Build column is filled from it.

### Fixed

- `apply` left the manifest's build tag empty.
- The 0.4.0 entry omitted two `assess` JSON fields: `discoveryGaps` (what launcher discovery could
  not read, apart from the anti-cheat `unchecked` list) and `antiCheat.reviewId` (the id
  `-AntiCheatReviewId` must repeat).

## [0.4.0] - 2026-09-23

### Added

- Launcher discovery for Steam, Epic Games Launcher, EA app and legacy Origin, Battle.net, GOG
  Galaxy, Ubisoft Connect, and the Xbox app and Game Pass. A new read-only `discover` verb lists
  installed games per launcher, what it could not read, and runtime DLL candidates; `setup check`
  step 7 runs it. `assess` prints `launcher`, `launcherSource` and `gameName`. Locations are in
  the new `reference/launchers.md`.
- `assess` and `apply` read the anti-cheat sources themselves: the on-disk scan, AreWeAntiCheatYet
  `games.json` fetched live and pinned to the commit SHA it read (matched by Steam app id or by
  name with the ™, ® and ’ glyphs normalized; only a non-empty `anticheats` list counts), and for
  Steam the store page's anti-cheat section, read with the age-gate cookies. Battle.net titles are
  a signal on Blizzard EULA 1.C.i and 1.C.ii, quoted in full in `reference/anticheat-posture.md`.
  `assess` reports `antiCheat.status`: `signals`, `unknown`, or `none-disclosed` (Steam only).
- Xbox app: `apply` refuses a `WindowsApps` path before any write, and every `apply` runs a write
  probe before the snapshot.

### Changed

- Anti-cheat is now a refusal by default with a typed at-own-risk acknowledgement, replacing the
  absolute refusal. `apply` refuses on any signal or an `unknown` status unless
  `-AcceptAntiCheatRisk` matches the game name, with `-AntiCheatResearch`, `-AntiCheatSources`,
  and `-AntiCheatReviewId`, which binds the acknowledgement to the game, status, signals and
  unchecked sources the user reviewed; any change after the review refuses.
  The router shows every signal and unchecked source and runs live ban and block research before
  it asks. The manifest records the acknowledgement, the signals, the research and its sources,
  and the AreWeAntiCheatYet commit; the ledger row repeats them. The plugin never disables,
  bypasses or tampers with an anti-cheat.
- A missing Steam anti-cheat section no longer clears a game by itself. It means only that no
  kernel anti-cheat was disclosed. The status is `none-disclosed` only with nothing on disk and an
  AreWeAntiCheatYet entry under the game's Steam app id that lists no anti-cheat. A title with no
  AreWeAntiCheatYet entry, or a fetch failure, is `unknown`.
- `assess` JSON: `requiresWebCheck` is replaced by `antiCheat` and `acknowledgementRequired`.
  `verdict` `refused` now means only a `WindowsApps` path.
- `provision -Runtime` scans every discovered game's install folder, not only Steam libraries.

## [0.3.0] - 2026-09-23

### Added

- Per-game presets. Shipped presets live in `skills/dlss5/presets/<key>.json`; a local override
  with the same key in the data directory's `presets` folder wins per ini key. `assess` reports
  the matching preset (by Steam app id or exe name) with each key's source, and `apply -Preset
  <key>` writes its ini keys and records them in the manifest (`preset`, `iniEdits`).
- A preset may set only `Dx11Upscaler`, `RestoreComputeSignature` and `RestoreGraphicSignature`.
  `apply` refuses before any write on any other key, on `AutoCapture` whatever its value, on a
  value that is not a plain token, and on a malformed preset key. A preset key missing from the
  build's ini rolls the apply back.
- Shipped presets: `cyberpunk-2077` (proxy `dxgi.dll`, manual settings only) and `007-first-light`
  (`RestoreComputeSignature=true`, conditional per the wiki). Each carries its sources, as-of dates
  and a recheck trigger.
- `SKILL.md`: the apply confirmation lists the preset keys and their sources, apply and tune print
  the preset's manual settings as a setup guide, the ledger Notes record the preset, and a research
  step writes a local preset from trusted sources for a game with no shipped one.
- `reference/presets.md`: format, allow-list, merge rule and shipped presets.
- `candidate-selection.md`: SEO mod sites are listed as untrusted.

### Fixed

- `assess` and `apply` counted the mod's own upscaler copies (the fork's `OptiScaler\` folder
  ships FSR and XeSS DLLs) and listed duplicates. Files under the mod's folders and files this
  game's manifest names no longer count, and entries are unique by path.

### Changed

- `-RestoreComputeSignature` now targets `[Hotfix]`, the section both pinned builds use.

## [0.2.0] - 2026-09-23

### Added

- `assess` verdict `not-a-candidate`: the game tree holds no DLSS, FSR 2+ or XeSS DLL, so the mod
  has no upscaler to hook. `apply` refuses it before any write, like `unknown`; there is no
  override flag. The router tells the user the mod will not help and names the user-driven path
  (a wiki-listed upscaler mod, then `assess` again).
- `reference/candidate-selection.md`: requirements, the detected DLL names, non-candidates, engine
  notes, and trusted versus untrusted per-game config sources.
- `tuning-guide.md` troubleshooting row for NR that looks inert with a healthy log.

### Changed

- `assess` JSON: the `dlss` field is replaced by `upscalers`, one entry per DLSS, FSR or XeSS DLL
  with its `family`. It matches exact upscaler names, so frame generation, ray reconstruction and
  `nvngx_dlssnr.dll` no longer count.
- `upstream-watch.md` and `fork-comparison.md`: wilsjo2 `v0.8.91` is the newest prerelease,
  releases from `v0.8.5` ship `SHA256SUMS.txt`, and #56 is still open with no maintainer reply.
  The pins are unchanged.

## [0.1.1] - 2026-09-23

### Changed

- The default `data_dir` is now `Documents\Gaming\dlss5`, so dlss5 state no longer claims the
  whole `Documents\Gaming` folder. When `data_dir` resolves to the default, the script refuses
  every verb but `refetch` and `selftest` while the legacy `Documents\Gaming\state\` has entries
  and the new default's `state\` has none, and `setup check` step 9 reports it as FAIL. Move `runtime\`, `state\`,
  `builds\`, `cache\` and `LEDGER.md` into `Documents\Gaming\dlss5`.

## [0.1.0] - 2026-09-22

### Added

- `dlss5` action router (assess, apply, remove, status, tune, refetch) over the
  `Invoke-Dlss5Mod.ps1` script, and a `setup` skill with the uniform check/apply contract.
- `data_dir`, `runtime_dll` and `runtime_source` options. State lives in `data_dir`, outside the
  plugin data directory, so it survives uninstall.
