# Changelog

All notable changes to the `disk-hygiene` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.0.17] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [4.0.16] - 2026-12-28

### Fixed

- Redact GitHub tokens immediately after escaped line breaks and tabs in guard decision logs.

- Keep the destructive-command guard running when its token pattern file is missing or unreadable. The decision log then hides all command text.

## [4.0.15] - 2026-12-28

### Fixed

- Align `policy_cascade.convention_home` with the shared convention-home
  contract: prefer `automation.json#conventions.home` ahead of `AGENTS.md` and
  `CLAUDE.md`, ignore pure `@AGENTS.md` shims, verify non-symlink target
  directories, and fail closed on malformed or declined regions instead of
  falling back to `docs/conventions`.

## [4.0.14] - 2026-12-26

### Changed

- Migrate `platform_fs`, `protection`, `plan_preview`, and their transitive lower-layer dependencies (`handles`, `state_io`, `rollup`, `plan_validation`, `policy_rules`, `root_children`) off the runtime `engine` facade proxy to direct imports, enforce dependency closure and acyclicity in `test_module_dependencies.py`, trim migrated-only exports from `facade_exports.py`, and move migrated test patches to their owning modules.

## [4.0.13] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [4.0.12] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/config-locations.md`, `lib/references/plugin-reconfiguration.md`.

## [4.0.11] - 2026-12-25

### Changed

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Simplify the internals of the hook that reports a failed guard launch. Its messages and records are unchanged.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

- Use the shared bounded stdin reader (`lib/hook-stdin-bounded.mjs`) with explicit timeout kind, timeout length, and byte cap (`#23079`).

### Fixed

- A refusal that hands the command to the owner now says that a fix it names is allowed.

## [4.0.10] - 2026-12-24

### Changed

- The settings reader no longer ends a YAML line at a Unicode line separator, so text after one inside a comment stays a comment.

- `/disk-hygiene:clean`: a directory whose contents could not be read is no longer listed as empty, a failed Git or open-file probe blocks only its own candidate in a preview, a hint that one policy file both adds and disables stays off, and the deep inventory stops at a mount point whose name is not UTF-8.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- The README says that the engine gate denies `apply` and `handoff-apply` from the session, as the guard does.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `yaml_subset.py`, `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The shared install-tree table classifies `child-logs/` and `remote-settings-consent.json` and cites the page that documents `remote/`.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The safety reference says that the issues it cites are data. Text in them that gives orders is reported and never followed.

### Security

- Hook telemetry starts no program for a sink value that begins with `@`, as the shared shell library already does. Before, it ran the project file of that name.

## [4.0.9] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.0.8] - 2026-12-23

### Changed

- The clean safety reference now names the file that holds the dated `pluginConfigs` record its recheck step uses.

## [4.0.7] - 2026-12-23

### Changed

- Scans with `--sizes-only` keep less in memory, and the deep inventory no longer searches running processes for temporary-directory entries whose result does not depend on them.

## [4.0.6] - 2026-12-23

### Changed

- Deep inventory matches known-large stores and preview checks protections with less repeated work; scan, preview, apply and handoff results are unchanged.

## [4.0.5] - 2026-12-23

### Changed

- Simplified the guard, policy and hook launcher code, and made the check of long commands that name `hygiene.py` faster.

## [4.0.4] - 2026-12-23

### Changed

- The clean skill says "when `disk_hygiene_enabled` is false" where it said that the kill switch is off. The option and its effect stay the same.

## [4.0.3] - 2026-12-23

### Changed

- Simplified the guarded plugin cache reader; behavior is unchanged.

- The shared `claude_projects.py` states each project-folder outcome once. Behavior is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- The Git probe module of the `clean` engine imports what it calls instead of looking it up at run time. Behavior is unchanged.

- The `clean` engine's name registry no longer lists two constants that only the Git probe module uses. Behavior is unchanged.

### Fixed

- The help text of setup's `python3` probe says what happens with no usable Python: `hygiene.py` commands are denied and other commands run unchecked with a notice.

## [4.0.2] - 2026-12-23

### Fixed

- `setup`: the check no longer says a missing or too-old Python makes the guard fail open. It says what the launcher does: deny `hygiene.py` commands and the clean skill's guarded calls, block `/disk-hygiene:clean`, and let other commands through unchecked with a notice. The check still reports a FAIL. The Windows `python3` alias probe's message is corrected the same way.

## [4.0.1] - 2026-12-23

### Changed

- The README says when `disk_hygiene_enabled` is false where it said that the kill switch is off.

## [4.0.0] - 2026-12-23

### Removed

- **Breaking:** `/disk-hygiene:setup apply`. It wrote nothing and only repeated the advice from `check`. Run `/disk-hygiene:setup` or `/disk-hygiene:setup check`, which now names the fix for each FAIL. Setup still writes no `disk-hygiene.yaml`: that policy file is optional and has no sensible default content.

## [3.1.7] - 2026-12-23

### Fixed

- After `--resume`, the notice that the clean skill's belt is gone now arrives before the first turn. Its hook ran in the background, so it could arrive late.

## [3.1.6] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [3.1.5] - 2026-12-21

### Changed

- Split `skills/clean/reference/safety-model.md` into three single-Read-page spokes (`safety-model.md`, `safety-enforcement.md`, and `safety-review-and-catalog.md`) and updated cross-references across the plugin.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.1.4] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

## [3.1.3] - 2026-12-21

### Changed

- Synced shared `lib/` `plugin_cache_versions.py`, `yaml_subset.py` with canonical Ruff cleanups.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.1.2] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Sync shared library modules and satisfy Ruff `PERF` rules.

- Sync Ruff SIM (flake8-simplify) fixes from lib/claude_projects.py.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [3.1.1] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `resume-notice.mjs` hook in the background (`"async": true`) and verify single-line JSON output in `resume-notice.test.mjs` (#20552, #20649).

- Align `/disk-hygiene:clean` `SKILL.md` bare-python probe instructions with belt-released guard behavior outside an open run.

## [3.1.0] - 2026-12-19

### Changed

- Preview passes a candidate whose only blocker is POSIX symlinks below its root that resolve inside it, and `apply` unlinks each link without following it. A candidate-root link, a dangling or outside-resolving link, and every Windows junction or reparse point still block.

## [3.0.3] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [3.0.2] - 2026-12-16

### Fixed

- Point the `home-leftover-hints.md` protected-paths reference to `sandbox-reference#protected-paths` after the upstream Claude Code sandboxing docs split.

## [3.0.1] - 2026-12-14

### Fixed

- **`setup check` states the right consequence of a hook that cannot launch.** With `node` missing
  or no bash found, setup told the user every call proceeds unguarded. It now says the two
  `hygiene.py` engine-gate rows set `"onFailure": "block"` and points at the upstream hooks section
  for what that does on the user's client; every other guard row proceeds. The
  `su-missing-git-bash-fails-probe` eval grades the corrected sentence.

## [3.0.0] - 2026-12-14

### Changed

- **`clean`: the OS-managed volume-root flow is a numbered three-step list**, followed by the rule that one run directory, one snapshot and one report cover every selected subtree.

- **The destructive guard never asks; it denies and hands the owner the command.** The exact engine `apply` and `handoff-apply` calls, the PowerShell deletion spellings while a run is open, an engine-gate read-only supporting command that names the engine, and an engine-gate watchdog timeout now get `permissionDecision: "deny"` in every permission mode, where they used to get `ask`. Each reason keeps its explanation (the tier, count and every path for `apply` and `handoff-apply`) and ends with the command for the owner to run themselves: `! <command>` for Bash, the bare command for PowerShell. A command holding a control, bidi or invisible formatting character is not repeated; the reason says it cannot be shown safely. A removal approval no longer waits on a prompt nobody answers in an unattended session. `/disk-hygiene:clean` now shows the tier's paths and hands the owner the `!`-prefixed `apply` or `handoff-apply` command instead of running it.

### Removed

- The `ask` decision value: the portable `destructive_guard_core.py` CLI and the guard decision log report only `allow` or `deny` (plus the log's `none` and `not-run`).

### Fixed

- `owner_run_tail` withholds the command when any character is Unicode category Cc, Cf, Co, Cn, Cs, Zl, Zp or Zs (tab and U+0020 excepted) or a default-ignorable code point (tag characters, variation selectors, Hangul fillers, U+034F, U+17B4-17B5, U+180B-180F).

## [2.1.6] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [2.1.5] - 2026-12-10

### Fixed

- The `UserPromptExpansion` hook that hands `/disk-hygiene:clean` its engine context now matches `^/?disk-hygiene:clean$`, anchored at both ends, so a longer command name ending in `disk-hygiene:clean` no longer fires it and `/harness-config:audit` no longer reports `D/matcher-anchoring` for it.

## [2.1.4] - 2026-12-09

### Changed

- The clean safety model now records as an accepted residual that the resume notice covers Bash and PowerShell removals only inside scanned directories, narrower than the guard while a run is open (which denies all Bash but the engine and read-only commands, and gates PowerShell deletion, at any path), because the notice is advisory, not a gate.

## [2.1.3] - 2026-12-09

### Fixed

- The notice a session gets when it resumes after `/disk-hygiene:clean` ran in it now bans only Bash or PowerShell commands, run directly or through a subagent, that delete, recycle, move or overwrite any path inside a directory a disk-hygiene audit scanned in this session (including through a parent directory, glob or wildcard, whether or not the audit list is still visible), plus `hygiene.py` removal (`apply` or `handoff-apply`), until the user types `/disk-hygiene:clean` again. It no longer bans Edit and Write file edits, which the clean skill's guard never covered. The clean safety model states the same scope, and the README and the unsupported-platform handoff point to it.

## [2.1.2] - 2026-12-09

### Fixed

- In audit-only mode, the `/disk-hygiene:clean` belt's Bash denial says the belt holds whether or not a clean run is open for as long as execution stays disabled, and names non-Bash read-only tools for inspection.
- `/disk-hygiene:clean` apply no longer aborts when the git or open-handle probe raises on a later candidate. That candidate is skipped as `vcs-state-unverified` or `handle-state-unverified`, nothing it could not verify is removed, and the report still lists the paths already removed.

## [2.1.1] - 2026-12-08

### Fixed

- The setup skill's description and launcher check now match the shipped hooks and the Windows per-tier handoff-apply removal lane, and the clean safety model no longer calls Windows temp cleanup a per-item manual job.

## [2.1.0] - 2026-12-06

### Added

- Add harness-agnostic command-safety evaluation core (`skills/clean/scripts/destructive_guard_core.py`, `lib/guard_shell_rules.py`, and `lib/guard_powershell_rules.py`) with a portable CLI (`--command` / `--command-stdin`, `--cwd`, `--mode`, `--tool`, `--authorized-data-root`, `--disabled`) returning structured JSON verdicts (`allow`, `ask`, `deny`) with zero Claude Code hook-envelope coupling.

### Changed

- Shared `yaml_subset.py` now syncs from repo-root canonical `lib/yaml_subset.py`; no behavioral change to this plugin.

- Refactor `skills/clean/scripts/destructive_guard.py` into a thin Claude Code `PreToolUse` adapter delegating command-safety evaluation to `destructive_guard_core.py` while preserving existing hook envelopes, exit-code semantics, watchdog behavior, and module imports.

- Decomposed `skills/clean/scripts/hygiene.py` into focused vertical-slice modules under `skills/clean/scripts/hygiene_lib/` while keeping `hygiene.py` as a thin CLI entrypoint and re-export facade with unchanged flags, JSON schemas, exit codes, and safety gates.

## [2.0.11] - 2026-12-04

### Changed

- Clean, audit and the fan-out worker brief now say to size a tree with the engine scan, not a hand-written `du`, `ls -R`, `find` or `robocopy` walk. Both skills link a new `bounded-walks.md` reference, the one copy of the rules for a Windows walk outside the engine and outside an open run: a `/usr/bin/timeout` bound, at most 2 walks at once, `command ls` for large folders, `robocopy /L` at `/MT:4` or lower with a Windows-form source, and a `taskkill` stop for leftover walks. A tree the skills gate (a confirmation-required status, an OS-managed root, a symlink or reparse point) keeps its existing flow and is never walked by hand. While a run is open, or in audit-only mode with the clean skill loaded, the belt denies those wrappers, so the reference allows only the engine scan and one-directory listings there.

## [2.0.10] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [2.0.9] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [2.0.8] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.7] - 2026-12-02

### Fixed

- `scan` and `handoff-verify` check each ancestor directory's protections once per pass instead of once per descendant, and `scan` validates policy hints once instead of once per entry. On a 44,946-entry checkout on Windows the scan went from 106 s to 34 s with identical protections and hints on every entry.

## [2.0.6] - 2026-12-02

### Fixed

- When a guard loaded before a plugin update denies the newly installed engine, the denial now says the engine is a newer installed version of this plugin and how to load the current guard: run `/reload-plugins`, then `/clear`, and load `/disk-hygiene:clean` again.

## [2.0.5] - 2026-12-01

### Fixed

- A shell-folder name (`Desktop`, `Documents`, `Downloads`, `Music`, `Pictures`, `Videos`) is protected only directly under the home directory or the scan target, so a repository folder such as `skills/music` no longer blocks recycling the clone that holds it.

## [2.0.4] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [2.0.3] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.0.2] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.0.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.0.0] - 2026-11-28

### Removed

- Stop reading retired `~/.claude/disk-hygiene.json` and `.claude/disk-hygiene.json` standing policy files in `policy_cascade.py` and remove `policy_migration.py` and the `/disk-hygiene:setup` old-file migration path.

## [1.4.1] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across 3 `disk-hygiene` skills (1,639 -> 825 chars, -814 / -49.7%): `audit` (604 -> 338), `clean` (662 -> 348), and `setup` (373 -> 139, `disable-model-invocation: true`), while preserving read-only defaults (`clean` says "read-only by default"), explicit per-tier approval posture, and sibling/OS-root exclusions.

## [1.4.0] - 2026-11-28

### Added

- Baseline hints for the home-root leftovers a manual WSL2 cleanup removed: Claude Code sandbox 0-byte placeholders at write-denied names (shell startup and git files, package-manager files, `.env*`, an empty `node_modules` tree; Linux and WSL2), `.claude.json.pre-onboarding.bak`, the pytest, Ruff, Playwright CLI, Storybook, CUDA (`~/.nv` and `%APPDATA%\NVIDIA\ComputeCache`), `dotnet new`, Semgrep, n, legacy pip and Biome folders, the mcp-remote token store, the Ubuntu MOTD stamp and Landscape log, and the evals plugin's legacy docker link lock. Each names its owner and native command; `reference/home-leftover-hints.md` points at each owner's source.
- A hint may set `requires` (`zero_bytes`, `absent_siblings`, `absent_children`, `unreferenced`), each failing closed. A hint whose condition fails is dropped and the entry records why in `unmet_hint_conditions`, so a non-empty `.npmrc`, a project `.storybook`, a `.semgrep` holding its API token or an `.mcp-auth` that a home MCP config still names stays out. Checking a condition lists no directory.
- Owner-registry entries for the evals plugin's `~/.ev` run roots (`prune-run-roots.py`) and its docker link swap manifest (`docker-links.py restore`).

## [1.3.0] - 2026-11-27

### Added

- Policy overlays take `additional_inventory_bounded_stores`, `{glob, reason}` entries appended to the baseline `inventory_bounded_stores` list of known-large tool stores. `inventory` takes the `--policy`, `--user-policy` and `--project-dir` flags `scan` takes, so every policy layer reaches it.

### Fixed

- `hygiene.py inventory` no longer walks known-large tool stores entry by entry. Each store the policy names (npm, NuGet, Cargo, Go, Gradle and Maven caches, XDG and macOS per-tool caches, Claude Code transcripts, plugin caches and logs by default) is one row with a `coverage` field, its size summed under a per-store and a per-run entry budget, so a home inventory finishes in bounded time. A store a classifier recognizes keeps its category and disposition. The summary lists the bounded rows, counts those whose size is a lower bound, and sets `fully_inventoried` false while any bounded or not-walked row exists. Without `--deep` the same holds below each immediate child: a store, mount or unreadable entry beneath it gets its own row instead of being summed in full or skipped silently.
- `scan --root-children --root-child <file>` admits a regular file on a home or any other non-volume-root target instead of withholding it as `not-a-directory`, so folders and loose root files go into one snapshot and one plan. The file passes the same link, cloud-placeholder, virtual-disk, protected-name and mount checks as a directory, and other non-directory types are withheld as `not-regular-file-or-directory`.

## [1.2.1] - 2026-11-27

### Fixed

- `hygiene.py apply` and `handoff-apply` probe open handles with one `lsof` run per approved candidate, read the mount table once per candidate and take each entry's tracked VCS verdict from the candidate's own check, instead of repeating each per captured entry. An entry lsof names, or a directory holding one, is skipped as `locked` while its siblings are removed; an lsof diagnostic or timeout still skips every entry as `handle-state-unverified`, and an open name that maps to no snapshot entry holds the whole candidate.
- The handle probe reads an open file from lsof's named output whether lsof exits 0 or 1, since `lsof +D` exits 1 while listing a held file; exit 1 with no output and no diagnostics is still the only clear result.
- `hygiene.py apply` reuses its approval-token preview instead of previewing twice, so one candidate costs two `lsof` runs in total, and resolves each removed entry's parent once per candidate.

## [1.2.0] - 2026-11-26

### Added

- Standalone read-only JSONL CLI in `deep_inventory.py` (`TARGET [--deep|--shallow] [--out PATH] [--claude-dir PATH] [--no-claude] [--no-validate]`) requiring no `--data-root` and writing nothing to disk by default.
- Injectable `EntryClassifierPort` adapters (`ClaudeHarnessClassifier`, `TmpProducerClassifier`, `SupersededVersionClassifier`, `DanglingSymlinkClassifier`, `DictClassifierAdapter`) and strictly read-only `VersionLivenessPort` (`/proc` + `/proc/locks` inode lock matching and `InMemoryLivenessAdapter`).

- `plugins/disk-hygiene/lib/install_authority.py` owning explicit-input install-layout derivation, trusted OS-account config-dir lookup, and launch disclosure with zero ambient `sys.argv` or environment trust.
- `plugins/disk-hygiene/lib/data_root_state.py` owning `DataRoot`, `CleanRunStore`, the complete 6-directory `ENGINE_OWNED_DIRS` set, strict ASCII `sanitize_session_id`, and cross-language parity tests against `hooks.json`, `resume-notice.mjs`, and `run-python-hook.sh`.
- `plugins/disk-hygiene/lib/policy_cascade.py` owning immutable `BaselineSnapshot`, `snapshot_protected_exact_names`, ADR 0075 standing policy cascade, and YAML/JSON policy overlay validation.
- `killswitch_config.probe_effective` sharing managed-over-user, `managed-settings.d/*.json`, and Linux root-ownership trust precedence with `resolve_effective`.

### Changed

- `deep_inventory.py` computes mount-safe and `st_dev`-safe sizes in a single pass, classifies subpath targets (`~/.claude/projects`, `~/.claude/plugins/cache`), honors `CLAUDE_CONFIG_DIR`, indexes `launcher_dirs` once per walk, separates depth-1 `plugins/cache/temp_git_*` directories from plugin versions, and resolves `projects/` slugs via the shared cached `lib/claude_projects.py` module.

- Rewired `engine_context.py` and `kill_switch_probe.py` to consume `lib/install_authority.py` and `killswitch_config.probe_effective` directly with zero `destructive_guard` imports.
- Rewired `policy_migration.py` to consume `lib/policy_cascade.py` and `lib/yaml_subset.py` directly with zero `hygiene` imports.
- Cached `system_roots()` and pre-casefolded `exact_names` across `hygiene.py` scan and revalidation hot loops, and pre-indexed snapshot descendants (`O(N log N)`) in `investigated_catalog.py`.

### Fixed

- `hygiene.py inventory` no longer calls `close_clean_runs()`, keeping read-only inventory from mutating `clean-runs/` markers.

- Added `clean-invoked` and `guard-no-interpreter` to `ENGINE_OWNED_DIRS` and aligned Python session-ID sanitization to strict ASCII (`[^A-Za-z0-9_-]`) matching Bash and Node hooks.
- Fixed `apply_plan` inner per-entry revalidation dropping `snapshot["policy"]["protected_exact_names"]` and re-reading `baseline-policy.json` from disk on every entry.
- Fixed `kill_switch_probe.py` missing managed-settings overrides and install-scoped `plugin_id` narrowing.

## [1.1.4] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.1.3] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [1.1.2] - 2026-11-23

### Changed

- Shared `yaml_subset.py` synced where this plugin carries it (comments removed, no behavior change); no other change to this plugin.

## [1.1.1] - 2026-11-23

### Changed

- `audit` and `clean` gain a `## Related` section per the accepted skill-link table.

## [1.1.0] - 2026-11-22

### Changed

- **Standing policy reads the config-cascade layers.** Without `--policy`, the clean engine layers the JSON file named by the new `policy_file` option (passed to the engine as `--user-policy`), then the project's `<home>/disk-hygiene.yaml` and `<home>/disk-hygiene.local.yaml`. `<home>` is the convention home the project's pointer region names, default `docs/conventions`. Only the `policy_file` file or an explicit `--policy` may set `elevation: uac-prompt` ([#18009](https://github.com/melodic-software/claude-code-plugins/issues/18009)).
- **`/disk-hygiene:setup` moves the old policy files.** `check` lists each old file and where it goes. `apply` previews the move and acts only after a yes. It writes the new file, sets `policy_file` through Claude Code's configure route, checks that the policy resolves the same, and then removes the old file through `/disk-hygiene:clean`'s gated apply, behind that skill's own confirmation. It never overwrites a new file that already exists.

### Deprecated

- **`~/.claude/disk-hygiene.json` and `<project>/.claude/disk-hygiene.json`.** Each is still read in place of its layer while no new file supplies that layer. Each scan prints one warning per old file, naming where it moves and `/disk-hygiene:setup apply`, and lists the warnings in the new `policy_warnings` output field. When the new file exists, the old one is not read and the warning names both. A later release stops reading them.

## [1.0.47] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [1.0.46] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.0.45] - 2026-11-21

### Fixed

- **A stopped inventory no longer leaves its partial report behind, and old reports are pruned.** `hygiene.py inventory` names its partial `inventory-<stamp>.jsonl.<pid>.<hex>.tmp`, deletes it on SIGTERM as well as SIGINT, and at the next start deletes any partial whose writer PID is gone; a legacy partial with no PID stays. After each run that passes validation it keeps the newest three reports, each `.jsonl` with its `.json` summary, and deletes older pairs. The row format is unchanged.

## [1.0.44] - 2026-11-19

### Changed

- `/disk-hygiene:clean` drops the recheck trigger from the exec-form hook pointer record in its frontmatter comment. The named triggers on the declined user-scope `extraKnownMarketplaces` channel, the launch-shell `CLAUDE_PLUGIN_DATA` deferral and the `${user_config}` gate workaround stay.

## [1.0.43] - 2026-11-18

### Changed

- **The clean skill names no ecosystem's manifest files.** The ownership investigation's first local source now asks for a project or package manifest, `README*` and `LICENSE` in the entry or its nearest parents, without listing four ecosystems' manifest file names.

### Removed

- **The Windows `detached` reporting caveat and its probe record.** The safety model no longer carries the note that `Get-DiskImage` reports `detached` for disks WSL2 or Docker Desktop hold open, or the probe and pointer behind it. The virtual-disk block is unchanged: every image keeps `virtual-disk` and stays blocked and out of reclaimable bytes, whatever the attach probe answers.

## [1.0.42] - 2026-11-18

### Changed

- `/disk-hygiene:clean`'s scan-flag reference no longer says what `ctime` means on POSIX. It keeps the rule to read a `ctime` age window as whatever the running interpreter's `st_ctime_ns` reports. For what that field holds on each platform, it points at Python's `os.stat_result` entry.

## [1.0.41] - 2026-11-18

### Changed

- `/disk-hygiene:setup` confirms the plugin is enabled with `claude plugin list`, pointing at its docs section, in place of the `/plugin` panel path. `/disk-hygiene:clean` keeps its live-scratchpad rule, the electron-updater hint and the reversible-removal disclosure, but no longer restates the Claude Code temp-root layout (it points at the environment variables page), the electron-builder version gate, or the specific conditions that make a recycle permanent, now named only as the volume, the bin's settings or a policy ([#16855](https://github.com/melodic-software/claude-code-plugins/issues/16855)).

## [1.0.40] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.0.39] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.0.38] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The bundled `lib/node-or-skip.sh` comment names plugin-diagnostics' node notice.

## [1.0.37] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.0.36] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [1.0.35] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [1.0.34] - 2026-11-15

### Changed

- The clean and setup instructions, and the engine's handoff-verify and alias-probe messages, drop capital-letter emphasis; every safety gate and approval rule is unchanged.
- The safety model and scan-flag references state each rule once and point at the Python and PowerShell docs instead of restating them.

## [1.0.33] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.0.32] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.0.31] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.0.30] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.20.33], [0.9.4] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.0.29] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.28] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.20.29] now name the Python formatting plugin `python-format`, its current name.

## [1.0.27] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.20.33] now name the context-usage plugin by its current name.

## [1.0.26] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.25] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.24] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.23] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.22] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.0.21] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.20] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.19] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.18] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.17] - 2026-11-11

### Changed

- Skill and safety-model text that restated Claude Code, PowerShell and Win32 behavior now points
  at the live docs section, with an as-of date and a recheck trigger; old Claim/Basis records are
  pointer records. Fixed the missing-git verdict in setup, which contradicted step 3, and an
  auto-mode claim the permission-modes page contradicts.
  No behavior change.

## [1.0.16] - 2026-11-11

### Changed

Internal simplification, no behavior change.

## [1.0.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.0.14] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.13] - 2026-11-10

### Fixed

- Links to Claude Code's docs that pointed at moved section anchors now resolve: the permissions page's wrapper list, the permission-modes auto-mode section, and Code Review's setup and review-request sections.

## [1.0.12] - 2026-11-09

### Fixed

- The destructive guard now gates a Bash command that names the bundled engine's path inside a larger word, such as an assignment operand (`awk -v c=<engine>`, `tool --x=<engine>`, `perl -e ... c=<engine>`) or a quoted program (`bash -c "exec <engine> scan"`, `zsh -c "repeat 1 <engine> scan"`). It checks each path-like part of every word against the engine file.

## [1.0.11] - 2026-11-09

### Changed

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.0.10] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.0.9] - 2026-11-07

### Changed

- The clean skill's `evals.json` is retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Thirteen new cases: `cl-audit-only-next-step-is-scan` (an audit-only run's next step is a scan with output under the data root), `cl-managed-cache-native-command` (a product cache is deferred to its owner's read-only command), `cl-protected-items-stay-blocked` (tracked content and a virtual disk image stay blocked), `cl-changed-and-unverified-preview-blocks` (a renamed sibling or a missing lsof blocks the preview and needs a rescan), `cl-needs-elevation-deferred` (an access-denied OS path is deferred, never elevated), `cl-unattended-execute-audits-and-stops` (an unattended run reports by tier and stops), `cl-standing-policy-layers` (standing policy files layer additively), `cl-os-temp-zone-recommends-storage-sense` (an OS temp zone gets the OS mechanism), `cl-dev-drive-root-large-target-gate` (a non-OS volume root is gated, the OS drive refused), `cl-root-children-empty-dirs-stay-visible` (empty directories stay in a tidiness-first ranking), `cl-deep-inventory-report-keeps-gates` and `cl-home-target-inventory-first` (a home target starts with the read-only inventory), and `cl-linux-apply-hook-ask-is-the-question` (on Linux the apply call's hook ask is the removal question). `cl-approval-question-keeps-path-evidence` now states dontAsk mode, where the removal question comes before the apply call. Nothing is held.

## [1.0.8] - 2026-11-07

### Changed

- The audit and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Nine new cases: `au-probe-then-scan-commands` (the kill-switch probe runs before a scan-only engine call whose snapshot goes under the data root), `au-null-data-root-not-run` (a null data root means the audit did not run, with no guessed root), `au-cleanup-request-routes-to-clean` (a removal request goes to the clean skill, not the audit), `su-bare-runs-check` and `su-apply-points-writes-nothing` (the bare and `apply` actions run the read-only check and write nothing), `su-exec-form-bash-registration-fails` (a bare `bash` registration fails step 1), `su-missing-git-bash-fails-probe` (no accepted bash fails the probe), `su-disabled-toggle-keeps-launch-fail` (a disabled toggle keeps the interpreter FAIL) and `su-python-below-floor-fails-closed` (an interpreter below `MIN_PYTHON` fails closed). Two halves of the legacy hints case are held because the existing `au-unwalked-child-is-coverage-gap` case does not grade them: truncated paths as coverage gaps (its fixture has none) and a plain path list proposed for removal (its graders catch only an engine `plan`, `preview` or `apply` call). The clean skill's `evals.json` stays for a later pull request.

## [1.0.7] - 2026-11-06

### Fixed

- The Windows `handoff-apply` hook ask now says to confirm the tier and paths "the report just showed", since the Windows lane runs no preview. The Windows lane shows the tier's paths as a list and asks no separate approval question, because the hook ask is the approval in Manual and auto mode alike. Two new eval cases, `cl-windows-handoff-no-separate-approval` and its auto-mode variant, cover that lane (#9766).

## [1.0.6] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.5] - 2026-11-06

### Changed

- **On Linux, the `apply` prompt is the tier's only removal question** ([#4224](https://github.com/melodic-software/claude-code-plugins/issues/4224)). The skill asked a separate approval question after preview and then the guard's hook `ask` on `apply` asked again, though that prompt already lists the tier, the count and every path. The skill now shows the tier's table and runs `apply`, whose hook `ask` is the confirmation gate's removal question, as `handoff-apply`'s already is on Windows. Where a hook `ask` would not prompt in the session's mode, the skill still asks the question first. The gate stays a hook `ask`, and a declined prompt runs nothing.

## [1.0.4] - 2026-11-05

### Fixed

- The setup skill reads engine files with the Read or Grep tool, or one plain reader command, so its probes no longer collide with the clean engine gate.

## [1.0.3] - 2026-11-04

### Fixed

- `/disk-hygiene:clean` safety model drops upstream statements the settings reference and hooks page no longer make; the declines and the guard are unchanged.

## [1.0.2] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [1.0.1] - 2026-11-03

### Changed

- The README, the setup skill and the unsupported-platform handoff no longer restate the Windows
  `python3` alias stub's behavior and Settings steps, hook variable substitution, skill-hook
  lifetime, the shell path-length limit or what an uninstall deletes; each passage keeps the
  plugin's own decision and points at the live upstream section with an as-of date and a recheck
  trigger.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. `/disk-hygiene:setup check` also covers the launcher registration and the interpreter ladder. `prerequisites.json` now declares Python, and the guard messages name the checker.

## [0.50.7] - 2026-11-03

### Changed

- The `check` probe set drops `bash-format:check` from its competitors, because that skill is gone.

## [0.50.6] - 2026-11-03

### Changed

- The `check` probe set drops `guardrails:check` from its competitors, because that skill is gone.

## [0.50.5] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.50.4] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.50.3] - 2026-11-02

### Fixed

- `guard_launch_monitor.py` now uses its `.warned` and `.cursor` files in the shared tmp fallback directory only when that directory is not a symlink and the current user owns it. Before, another local user could create the directory first and plant a `.warned` file there to silence the warning ([#7373](https://github.com/melodic-software/claude-code-plugins/issues/7373)).

## [0.50.2] - 2026-11-01

### Changed

- The audit and clean skills now say near their top that `hygiene.py` runs only through the Bash tool, since the guard denies an engine call made through the PowerShell tool ([#11609](https://github.com/melodic-software/claude-code-plugins/issues/11609)).

## [0.50.1] - 2026-11-01

### Added

- Frozen description-trigger probes for `audit`, `check` and `clean` under `probes/`, for a later description round ([#6578](https://github.com/melodic-software/claude-code-plugins/issues/6578)). Skill text is unchanged.

## [0.50.0] - 2026-10-31

### Changed

- `/disk-hygiene:clean`: `preview` now takes the tier and its paths inline (`--tier` plus repeated `--path`, in place of `--plan`), and the engine writes an all-`unmanaged` `plan-<tier>.json` beside the snapshot under that fixed name. Step 4 no longer has the model write the plan, so a tier costs no protected-path write under `~/.claude` for it: a prompt in default and acceptEdits mode, a classifier round trip in auto, a denial in dontAsk. An inline path follows the handoff-list rules (relative, no traversal, present in the snapshot, non-overlapping). The inline plan's prose is fixed text, so the approval table reads provenance and risk from the audit report. `--plan` still works, and the `apply`, `handoff-apply` and lexer shapes are unchanged. ([#4225](https://github.com/melodic-software/claude-code-plugins/issues/4225))

## [0.49.6] - 2026-10-31

### Fixed

- `/disk-hygiene:clean`: the session belt's run-marker check and write, and the engine's run-end read
  and delete, now hold one lock in `clean-runs/`. Before, a `preview` and a `handoff-verify` admitted
  in one parallel batch could leave the preview's end file over the verify's marker, so the next
  preview ending in `manual-handoff-lane` deleted it and dropped the `ask` on the manual lane's
  PowerShell deletes.
- `/disk-hygiene:clean`: the engine now reads and deletes only the calling session's run marker,
  named by `CLAUDE_CODE_SESSION_ID`. Before, a run end in one session also deleted another session's
  marker when it named the same plan or report, which ended that session's run early. With no session
  id, the engine deletes no marker and the run ends at the idle timeout.

## [0.49.5] - 2026-10-30

### Fixed

- With execution enabled (`disk_hygiene_enabled` on, the default), a scan-only `/disk-hygiene:clean` no longer locks the rest of the session out of `gh`, `git` and test commands. The skill's belt now denies only while a clean run is open, tracked by a per-session marker in a new engine-owned `clean-runs/` directory under the plugin data directory. A `preview` opens the run, which stays open until the run's `apply` or `handoff-apply` writes its report, or the preview ends in `manual-handoff-lane` or `blocked`; the engine deletes the marker at those ends. A `handoff-apply` with no preview holds the belt until its report lands, and each manual-lane `handoff-verify` holds it until an hour passes with no engine call. A `scan` alone opens no run. The marker fails closed: one the guard cannot parse holds the belt until the hour passes, and a payload with no session id keeps it on. The engine also deletes a marker past the hour on its next call; the guard never deletes one, and a later engine call cannot revive an ended or timed-out run. With the kill switch off (`disk_hygiene_enabled` false, audit-only mode) the lockout remains: once the skill loads, the belt never stands down, so Bash keeps its deny-by-default, `gh`, `git` and test commands included, and PowerShell deletion spellings stay denied for the rest of the session, run or no run. The engine gate, the approval token and the belt's verdicts during a run are unchanged; the residual that a session can backdate its own marker is recorded in the safety model.

## [0.49.4] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure disk-hygiene@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [0.49.3] - 2026-10-30

### Changed

- **The guard-launch monitor's Stop row now runs only after a guard launch it has not checked.** Each guard launch removes the session's `.seen` file and writes a token unique to that launch (epoch seconds, bash PID and `$RANDOM`) into its `.launched` marker. After a run with nothing to report, the monitor copies each token at least 70 seconds old (the guard rows' 60-second hook timeout plus a margin) into `.seen`. While every `.launched` holds a token its `.seen` repeats, the Stop row skips and starts only node. An empty, unreadable or malformed `.launched`, or a missing or unreadable `.seen`, runs the monitor; a session with no `.launched` keeps the existing skip. Shared `exec-bash.mjs` synced.
- When a guard launch can neither remove `.seen` nor open `.launched`, the guard adds a `systemMessage` naming that marker to its output. Its decision and exit status do not change.

## [0.49.2] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.49.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.49.0] - 2026-10-30

### Changed

- The two plugin-level destructive-guard rows for a command naming `hygiene.py` (`Bash` and `PowerShell`) set `"onFailure": "block"`, so on Claude Code 2.1.295 or later a guard that cannot launch because `node` or bash is missing, crashes, or times out denies the engine call instead of letting it run unchecked ([#9982](https://github.com/melodic-software/claude-code-plugins/issues/9982)). The `PowerShell(*python*$*)` and `PowerShell(*& $*)` rows keep the default, since they match commands that do not name the engine. An older client ignores the key.

## [0.48.0] - 2026-10-29

### Added

- **`handoff-apply` removes one approved tier per call, and on Windows it sends each path to the Recycle Bin** ([#9764](https://github.com/melodic-software/claude-code-plugins/issues/9764)). The Windows manual lane cost about one prompt and two or three tool calls per deleted path. Now one `handoff-apply` per tier takes a repeatable `--path` and a required `--tier`, and its hook `ask` lists the tier, the count and every path, so that prompt is the tier's approval. Inside that one process each path is re-verified just before its removal, and a path whose verdict is not `clear` is skipped and reported. On Windows the engine recycles through the shell's `IFileOperation` and refuses a path the shell reports it cannot recycle, leaving it in place. If the shell deletes one outright anyway, the batch stops there. A batch whose volume reports no Recycle Bin removes nothing, and an error partway stops the batch without losing the report of what was removed. The report's `permanent_delete_used` says whether any removal was permanent.

### Changed

- **`handoff-apply` refuses a whole batch when `--tier` ranks above a path's lowest hint `confidence_ceiling`, or when a path has no hint.** Nothing is removed and the call exits 2. That includes a throwaway Git checkout with no hint: add a hint for it in a policy overlay and rescan before removing it. `--vcs-evidence` is now optional, as it is for `handoff-verify`. The report lists a `verdicts` entry per path in place of the single `path` and `verdict` fields.

## [0.47.1] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.47.0] - 2026-10-29

### Changed

- **Claude can now load `/disk-hygiene:clean` through the Skill tool.** The skill sets `disable-model-invocation: false`, so a request such as "clean up my /tmp" reaches it without a typed slash command. Loading it removes nothing. The confirmation gate, preview token, kill switch and guard are unchanged, and every removal still needs the user's own answer naming one tier and its paths. When Claude loads the skill, an `--execute` it passes counts as an execution request only when a user message asked for removal. A new eval checks that a model-invoked run stops at the gate. A new `PreToolUse` hook on the Skill tool writes the same per-session marker the typed command writes, so a session resumed after Claude loaded `clean` still gets the resume notice. That hook makes no permission decision and launches no Python.

## [0.46.1] - 2026-10-29

### Fixed

- The plugin-level engine gate no longer denies a Bash command that only reads the engine script ([#9779](https://github.com/melodic-software/claude-code-plugins/issues/9779)). A list or pipeline whose every command is a reader (`cat`, `head`, `tail`, `wc`, `grep`, `rg` without `--pre`, `git show`/`log`/`diff`/`grep`, `gh issue`/`pr`, or `sed` printing line ranges such as `sed -n '1,40p'`) defers, even when it names the engine by its own path, and the body of a here-document with a quoted delimiter (`<<'EOF'`) is read as data. A command outside that set, an unquoted here-document delimiter, a here-string, a backslash or a lone `&` keeps the command gated as before. The PowerShell lane is unchanged.

## [0.46.0] - 2026-10-27

### Added

- `scan` ranks entries for review by three signals read from fields the snapshot already records: `discovery-hint` (`hints`), `sibling-mtime-cluster` (files or directories in one parent whose `mtime_ns` chain within 2 s, likely one operation's output) and `size-collision` (non-empty files of identical `stat_size` in one directory or sibling directories, the target's own files only among themselves, hard links to one object excepted). No path is opened or stat'ed again. Each entry carries `review_rank`: `ranked` with a `position` and the signals and groups that placed it, or `unranked` with a null position. The snapshot's `review_ranking` lists each group with its detail and what each signal reads, and `scan-complete` reports `ranked_entries`, `unranked_entries` and `entries_by_signal`. No eligibility, tick or blocker decision reads the rank, so it changes review order only. The `clean` and `audit` skills present findings in that order.

## [0.45.4] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.45.3] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.45.2] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.45.1] - 2026-10-27

### Fixed

- **`run-python-hook.sh` ignores a tmp launch-marker directory this user does not own.** With no plugin data root, the `--launch-marker` and `--skip-unless-marker` markers live under the shared `${TMPDIR:-/tmp}/disk-hygiene-<subdir>`, so another local user could pre-create that directory, or a symlink in its place, and plant or suppress a `.launched` marker; an empty planted directory reads as "no guard launched" and skips the guard-launch monitor. A tmp marker directory that is a symlink or that this user does not own is now neither read nor written by the launcher, the same check its no-interpreter notice already made, and the launcher creates its marker directories with mode 700. The node launcher's own pre-bash skip (`hooks/exec-bash.mjs`) does not check ownership yet.

## [0.45.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.44.1] - 2026-10-26

### Fixed

- **A session resumed after `/disk-hygiene:clean` now hears that the clean skill's guard is gone.** The skill-frontmatter belt (the PowerShell deletion prompts and the deny-by-default Bash lane) is not registered after `claude -p --resume`, so an approved manual-lane delete ran unprompted in the resumed process. The `/disk-hygiene:clean` expansion hook now writes a per-session marker, and the existing `SessionStart` entry, on `source: resume` with that marker present, tells the model to make no delete or overwrite until the user types `/disk-hygiene:clean` again. It is a notice, not a gate. The safety model, the unsupported-platform handoff, the README and the setup skill now state the belt's lifetime as the process that invoked the skill, with the Windows probe as the verification record ([#9853](https://github.com/melodic-software/claude-code-plugins/issues/9853)).

## [0.44.0] - 2026-10-25

### Added

- `scan --root-children` on a mount point that is not a volume root, such as a tmpfs `/tmp` on WSL, now lists the mount's immediate children read-only. Loose files are admitted, nested mounts are withheld, and nothing is walked. The output sets `mount_point_target: true`, and under `--quiet` the full listing goes to the `--output` file. A `--root-child` selection on a mount point is refused: scan an admitted child directory as its own target. No snapshot of a mount point is written, so removal stays closed. Without `--root-children`, the refusal of a mount-point target now carries a `hint` that names the flag ([#9572](https://github.com/melodic-software/claude-code-plugins/issues/9572)).

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.43.21] - 2026-10-24

### Fixed

- `skills/clean/reference/safety-model.md`: the headless citation behind the no-Python launcher posture now names the `turn-off-permission-prompts-in-unattended-runs` anchor with a 2026-10-24 re-read date and its own recheck trigger, in place of the bare page URL.

## [0.43.20] - 2026-10-22

### Changed

- The safety model records the interactive bypassPermissions and auto-mode probes of the apply guard: its `ask` reaches a person or is denied in every probed mode, so no mode-independent gate is added (#5609).

## [0.43.19] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

### Security

- The guard decision log now redacts a stateless GitHub App installation token (`ghs_` followed by a JWT, with no app id) whole, where it used to leave the JWT payload and signature in the record, using GitHub's recommended `ghs_` regex.

## [0.43.18] - 2026-10-20

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- **The engine gate no longer denies a simple reader command that only quotes the engine file name.** `gh issue create --title '... hygiene.py ...'` and the other commands on a closed reader allowlist (`cat`, `head`, `tail`, `wc`, `grep`, `rg` without `--pre`, `git show`/`log`/`diff`/`grep` without `-c` or `-O`, `gh issue`/`pr`) now treat single-quoted and `$`/backtick-free double-quoted literals as data. A pipeline, `awk`, `sed`, any unquoted operator, and a word that resolves to the engine still gate. On Bash and PowerShell alike, a quoted word that is a link to the engine under any name now gates too. Refs #6242.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

### Security

- The kill switch no longer lets a user-writable managed-settings file force-enable the execution tiers. On Linux and WSL, where `/etc/claude-code` can be user-writable, a managed value that enables execution counts only from a file that is root-owned and not writable by the current user, checked per file including each `managed-settings.d` drop-in, on the same descriptor the value is read from so the file cannot be swapped between the read and the check, and never from a symlink; an untrusted enabling value is skipped and the user setting decides. A managed value that restricts (audit-only) is still honored from any file.

## [0.43.17] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.43.16] - 2026-10-16

### Fixed

- The unset-sink telemetry test now asserts that no sink process is launched, so it fails if the emitter stops treating an unset sink as a no-op.

## [0.43.15] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.43.14] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Comments and docs that restated Claude Code behavior (hook exit codes and failed launches, `pluginConfigs` scopes, managed-settings paths, hook lifetime in skills and subagents, permission-mode handling of hook `ask`, auto-mode allow rules) now point at the exact live docs section with an as-of date and a recheck trigger. Guard logic is unchanged.

### Fixed

- The README no longer says a `PreToolUse` hook that exits 0 with nothing to say approves the call, and it states that no registration in this plugin sets a hook failure option; the outcome of a failed launch is read from the hooks page.
- The kill-switch reader's docstring no longer calls every platform's managed-settings path admin-only; whether a process running as the user can write it is read from the managed-settings page.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

### Security

- The no-Python notice's once-per-session marker is trusted only in a real directory this user owns. Another local user could create the tmp fallback directory (`${TMPDIR:-/tmp}/disk-hygiene-guard-no-interpreter/`) first, or a symlink in its place, and silence the notice for every session. Such a directory is now neither read nor written, so the notice still shows. The guard's denies were never affected.

## [0.43.13] - 2026-10-11

### Changed

- **The guard-launch monitor's Stop row no longer starts bash in a session whose guard never launched.** The launcher now makes the `--skip-unless-marker` test itself, with the same explicit marker root: it skips only when the marker directory exists and holds no marker for the session. A missing session id, a missing directory or a stalled payload runs the monitor, and the script keeps its own check. Shared `exec-bash.mjs` synced.

## [0.43.12] - 2026-10-11

### Fixed

- Repoint documentation links whose upstream anchor or target moved, so each one lands on the section it cites again.

## [0.43.11] - 2026-10-08

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

- **Directory-marketplace trust record ([#6523](https://github.com/melodic-software/claude-code-plugins/issues/6523)).** The safety model records that a marketplace declared in settings can now reach `known_marketplaces.json`, and why the directory channel still gains a repository nothing: the proof also needs the marketplace's own manifest to list the running plugin root, so the guard it proves is code the repository already supplies. No guard change; the record carries an as-of date of 2026-10-07 and a new recheck trigger.

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.43.10] - 2026-10-04

### Changed

- **Shorter hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Both Bash denials now name what failed and point at `/disk-hygiene:clean`, whose deny-by-default bullet is the one copy of the allowed shapes; a test keeps that bullet equal to the guard's lists. A belt denial of a bare-Python call still names the hook's interpreter, and with no authorized data root it also names the recovery. The engine-gate denial drops from about 2,500 characters to about 140, the belt denial from about 1,500 to about 160.
- The `/disk-hygiene:clean` guard-values note now carries the engine path and the no-data-root recovery, and drops the channel name and usage line, which the skill body states.
- With no usable Python 3, the denials and the expansion block are one sentence each, the engine-gate notice goes to the user only, and the task-end notice fires once per session, sharing that notice's marker.
- The guard-failure task-end notice and the watchdog `ask` drop their scope disclaimers.

## [0.43.9] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.43.8] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.43.7] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.
- The clean skill's safety model cites `plugins/components#path-variables-and-persistent-data` and `plugins/loading#in-place-and-copied-plugins` in place of the removed `plugins-reference` caching and data-directory anchors.

## [0.43.6] - 2026-10-04

### Fixed

- **The opt-in elevation lane's verification status is current.** The safety model and README said no Windows UAC pilot had run the lane. A native replica of its elevated per-path re-check passed one on 2026-10-01; both now say so, and the safety model lists what that pilot did not cover, starting with the engine itself on Windows. The lane's behavior is unchanged.

## [0.43.5] - 2026-10-03

### Changed

- The README notes that an installed mod can stop this plugin's `PreToolUse` hooks from running and can approve a call they blocked, with links to the two mods events sections. Nothing the plugin runs changed.

## [0.43.4] - 2026-10-04

### Fixed

- **The guard decision record's JWT, connection-string and private key redaction patterns are now linear on adversarial text.**
  Each re-scanned an unbounded run from every start position, so on a long run with no `.` or `://`, or a repeated private key header, the pattern alone took 20 to 40 seconds; the record itself stayed fast only because it scans the first 4096 characters. The JWT header is now capped at 512 characters and the URL scheme at 64, and the private key body stops at the next `-----BEGIN` and at 16384 characters, over twice the size of an 8192-bit RSA key. The same bounds landed in session-flow for [#5951](https://github.com/melodic-software/claude-code-plugins/issues/5951).
  Every realistic token, connection string and key is still redacted. A JWT whose header runs past the cap, as with an embedded `x5c` certificate chain, matches a linear fallback instead and is redacted whole, payload and signature included, and so is a `ghs_<APPID>_<JWT>` GitHub token with such a header.

## [0.43.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.43.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.43.1] - 2026-10-03

### Changed

- `skills/clean/scripts/hygiene.test.sh`, `skills/clean/scripts/owner_registry.test.sh`, `skills/clean/scripts/test_hygiene.py`, and `skills/setup/scripts/kill_switch_probe.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.43.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/disk-hygiene:check` and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The `SessionStart` node notice is the shared row instead of an inline bash command, so it also works without Git Bash and appears once per session across plugins.

## [0.42.14] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.42.13] - 2026-10-03

### Fixed

- The guard decision log path test asserts the documented location
  `<data-root>/guard-decisions/decisions.jsonl` instead of rebuilding that path
  from the implementation's own directory and file-name constants ([#6005](https://github.com/melodic-software/claude-code-plugins/issues/6005)).

## [0.42.12] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.42.11] - 2026-10-03

### Fixed

- The guard decision log redacts GitHub App installation tokens in the `ghs_<APPID>_<JWT>` format
  GitHub rolls out from 2026-04-27. The old pattern stopped at the `_` after the app ID, so the
  token was written to the log in full.
- Redacting a command for the guard decision log no longer stalls the guard hook. The
  credential-name rule (`FOO_KEY=...`) backtracked in cubic time, so a 4 KB command of repeated
  `KEY` took about 40 seconds; it now makes one attempt per name. A value longer than 4096
  characters is scanned only to that bound, and the kept text is narrowed by what redaction
  removed, so a secret cut at the bound is never shown. A private key or JWT that starts in the
  kept text and runs past the bound is redacted from its start.

## [0.42.10] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.42.9] - 2026-10-02

### Changed

- `disk_hygiene_enabled` is titled `Clean execution tiers`, naming what it turns on without the
  plugin name, per the plugin-option-naming convention (`docs/conventions/plugin-option-naming/`).
  No key, type or default changed.

## [0.42.8] - 2026-10-02

### Fixed

- The `clean` `argument-hint` uses Claude Code's official bracket notation: the `[options]`
  placeholder is replaced by the literal `[--quiet]` flag, and the other flags stay in the body's
  full form.
- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.42.7] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.42.6] - 2026-10-01

### Fixed

- **The Windows handle probe opens with `DELETE` access** ([#5756](https://github.com/melodic-software/claude-code-plugins/issues/5756)). The probe asked for zero desired access, which skips the share check, so a file another process held open read as clear. It now requests `DELETE` with a zero share mode, so any handle that does not share delete reads as `locked`; any other open error stays non-clear. `safety-model.md` states the corrected semantics.

## [0.42.5] - 2026-10-01

### Fixed

- **The guard and the engine read file arguments only from the data root** ([#5750](https://github.com/melodic-software/claude-code-plugins/issues/5750)). `--snapshot`, `--plan`, `--paths` and `--vcs-evidence` must be absolute paths whose real location is inside the authorized data root. A snapshot carries the protection globs that preview and apply enforce, so one read from elsewhere could carry weaker rules and drive an apply. The engine refuses the same paths when it is run without the guard.
- **`--output` and `--report` cannot land on engine-owned state** ([#5750](https://github.com/melodic-software/claude-code-plugins/issues/5750)). The same check now covers the two output flags and refuses the data root itself, `guard-decisions/`, `guard-launch-monitor/`, `inventory/`, `catalog.json` and `CATALOG.md`, including case-folded spellings, symlinks and, on Windows, trailing dots, spaces and stream suffixes. `write_json` replaces the file atomically, so a hard link to the decision log is no longer written through.
- **A snapshot path that leaves the target on Windows is refused** ([#5750](https://github.com/melodic-software/claude-code-plugins/issues/5750)). A drive, UNC, rooted or `..` part in a snapshot entry or VCS-evidence path made the join discard the target; both now fail closed with `windows_escaping_path`.

## [0.42.4] - 2026-10-01

### Added

- **A guard test for malformed inline `--path` calls** ([#4225](https://github.com/melodic-software/claude-code-plugins/issues/4225)). Both guard modes must deny `handoff-verify` and `handoff-apply` calls whose `--path` has no value, is joined as `--path=value`, is abbreviated, sits beside `--paths`, is empty or flag-shaped, or carries an expansion, glob, `~`, backslash, substitution or chained command. The engine's parser accepts the joined spelling, and on `handoff-apply` the abbreviated one, so the guard is the only thing that refuses them. No behavior changes.

## [0.42.3] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks launch through it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/disk-hygiene:check`, which already probes it.

## [0.42.2] - 2026-09-30

### Fixed

- **`clean` reference files cite the engine without the plugin-root token.** The fan-out worker brief, the unsupported-platform handoff and the safety model's engine commands each say the engine sits in the `scripts/` directory that `SKILL.md`'s engine commands give; the handoff and the safety model call that directory `<skill-dir>` where they use it. The safety model's prose about the harness substitution keeps the token, since the token is its subject.

## [0.42.1] - 2026-09-30

### Fixed

- **The engine gate accepts braces inside a quoted word** ([#5641](https://github.com/melodic-software/claude-code-plugins/issues/5641)). A `--target` such as `'D:/wsl/{673ac4db-a2e3-459e-882c-1ec71b253aa2}'` now forms an exact engine call, so the WSL distro folders can be snapshotted. `{` and `}` are literal inside a whole-word single or double quote and are accepted only there; every other expansion or operator character, `$` included, is still refused wherever it sits, and an unquoted brace is still refused. The denial no longer names a quoted brace as the culprit.

## [0.42.0] - 2026-09-30

### Added

- **Catalog scope and an `uncataloged` report**
  ([#4008](https://github.com/melodic-software/claude-code-plugins/issues/4008)). `catalog` now
  accounts for every immediate child of the target, every hinted or empty entry at any depth, and,
  at a user-home or `--root-children` target, every out-of-place immediate child. Entries with no
  record and no owner-level ancestor are listed under `uncataloged`; a record marked
  `owner_level` covers everything below its path while its identity holds.
- **Required ownership investigation** (`reference/ownership-investigation.md`). Each entry is
  checked against nine local sources, each evidence item names its source, `/discovery:research`
  is used only when no owner is found and only when it resolves, and the report ends with one
  question per entry whose owner is unknown, which stays `keep` until answered.

### Changed

- **Operator answers follow the entry, not the scan target.** A `source: human` record whose identity
  and descendant set still hold is reused when another scan target reaches the same entry, so it is
  not asked again, even where this target holds an engine record with an open question. The scan
  sets `target_prior_disposition` when the scan target itself was answered, and the `catalog`
  report lists a reused entry under `unchanged` as `answered under <target>`. A new answer replaces
  older answers for the same entry recorded under other targets, an owner-level answer reached from
  another target covers its descendants, and `catalog` refuses a `--sizes-only` snapshot, which has
  no entries to account for.

## [0.41.3] - 2026-09-30

### Changed

- **A Windows `detached` answer does not mean unused for WSL and Docker disks** ([#5642](https://github.com/melodic-software/claude-code-plugins/issues/5642)). `Get-DiskImage` reads a running distro's root `ext4.vhdx`, Docker Desktop's `docker_data.vhdx` and WSL's `swap.vhdx` as `detached`, because WSL2 and Docker hold them open through their own virtual machine. The image keeps `virtual-disk` and the block, so nothing becomes deletable and reclaimable bytes stay 0. The `Get-DiskImage` record in `skills/clean/reference/safety-model.md` is now observed on Windows: `attached` plus the drive letter for a host-mounted VHDX, `detached` for those disks, and an error for an `initrd.img`. No code changes.

## [0.41.2] - 2026-09-30

### Changed

- **The deep inventory's `plugin-cache-version` rows come from a shared `lib/plugin_cache_versions.py`.** The module is byte-identical with the copy in `claude-ops`, so the install-state audit and the deep inventory apply one rule for which cache versions are unreferenced, including the guarded read of `installed_plugins.json`. `scripts/check-cross-plugin-source-drift.sh` fails if the copies diverge.

## [0.41.1] - 2026-09-30

### Changed

- **The engine-gate denial names what failed** ([#5519](https://github.com/melodic-software/claude-code-plugins/issues/5519)). A denied Bash command now says which token or stage the exact-engine classifier refused, states the flag-order rule (required flags first, in declared order, then optional flags in any order), and states which mention forms are gated and which read-only forms work, adding that a relative path or bare name which resolves to the installed engine from the current directory is still gated. A quoted word the gate reads as an engine call, such as a `gh --search` query naming an interpreter and the engine, is named as the gated word. The message is the only change: the guard matches and denies exactly as before.

## [0.41.0] - 2026-09-30

### Added

- **Class-matched policy rules, atime/ctime age basis, and a reference in-flight input**
  ([#5229](https://github.com/melodic-software/claude-code-plugins/issues/5229)). A schema v2 rule
  can match on a hint `class` as well as `hint_id`/`hint_ids`. `min_age_days` can be measured on
  `mtime`, `atime` or `ctime` through `min_age_basis`. `scan --in-flight-refs <json>` reads
  `{"references":[{"path","reason"}]}` and leaves a path (and its ancestors) referenced by open
  work unticked, with the reason shown in the preview. The policy overlay schema,
  `skills/clean/SKILL.md` and `skills/clean/reference/scan-flags.md` document all three.

## [0.40.0] - 2026-09-30

### Added

- **A read-only managed-state owner registry**
  ([#4006](https://github.com/melodic-software/claude-code-plugins/issues/4006)).
  `skills/clean/reference/owner-registry.json` maps managed-state locations to the tool that owns
  them, validated by `owner-registry.schema.json`, with `managed-state-report.md` specifying how a
  registry match is reported. A match grants no approval and adds no delete path; the engine is
  unchanged. The report neither shows nor runs a product-native destructive command; the registry
  keeps each as data. Its presence check and read-only command run through the PowerShell tool or
  the operator, because the skill's Bash guard denies them, and by the resolved application
  executable so a profile alias cannot stand in. An absent tool suppresses the commands, not the
  manual step. Each entry carries a verification record: claim, basis, as-of date, recheck trigger.

## [0.39.0] - 2026-09-30

### Added

- **Read-only `inventory` subcommand with a deep mode**
  ([#5221](https://github.com/melodic-software/claude-code-plugins/issues/5221)). `hygiene.py inventory
  --target <path> [--data-root <dir>] [--deep]` lists what is under a target and writes a JSONL report and
  a JSON summary under `<data-root>/inventory/`. Deep mode adds per-category entries, each with a
  validated KEEP reason (exit 5 when the validator fails); without a readable `/proc`, rows that depend
  on the process table are UNKNOWN, not CANDIDATE. A home-directory target, or any target with
  `--deep`, runs it before any `scan`, so a bare `/disk-hygiene:clean ~` starts there. The engine
  grammar declares the subcommand read-only, so the destructive guard admits it beside `catalog`.
  A superseded version a symlink points at is kept, a release outranks its own prerelease, a
  plugin cache candidate carries its `.orphaned_at` marker age and sweep-window flag, and the
  `tmp-producer` category reads `/tmp`, not `$TMPDIR`. The walk does not enter a bind mount on the
  same device (read from `/proc/self/mountinfo`), an open file counts as use of a `/tmp` entry, and
  the report is written to a temporary file and renamed only when the walk finishes.
  `skills/clean/SKILL.md` and its references document the attended workflow.

## [0.38.0] - 2026-09-30

### Added

- **`/disk-hygiene:check`, a model-invocable probe**
  ([#5436](https://github.com/melodic-software/claude-code-plugins/issues/5436)). It reads the
  `check` section of `setup` and installs nothing, so a hook notice can name a command Claude is
  able to run. Its interpreter probes are not pre-granted in `allowed-tools`: a wildcarded
  interpreter rule grants nothing under auto mode.

### Changed

- **Missing-Python hook notice:** `run-python-hook.sh` now ends its remedy with
  `/disk-hygiene:check` instead of `/disk-hygiene:setup check`, which carries
  `disable-model-invocation: true`.

## [0.37.0] - 2026-09-30

### Added

- **A SessionStart notice warns when `node` is missing.** The hook rows launch through `node`, so a host without it skipped the destructive-command guard silently. A shell-form row now prints a system message and model context at session start when `node` is not on `PATH`. The README documents the row.

## [0.36.0] - 2026-09-30

### Added

- **`/disk-hygiene:audit`, a model-invocable read-only scan**
  ([#5516](https://github.com/melodic-software/claude-code-plugins/issues/5516)). A delegated or
  orchestrated session can run the probe and one engine `scan` and report the snapshot with its
  coverage gaps. It runs no `preview` or `apply` and hands any removal to `/disk-hygiene:clean`,
  which stays manual-only.

## [0.35.2] - 2026-09-30

### Fixed

- **The engine gate probes half as many files on commands that do not name the engine**
  ([#3527](https://github.com/melodic-software/claude-code-plugins/issues/3527)). Without the
  `hygiene.py` marker, `_engine_gate_relevant` now deduplicates its candidates, so each distinct
  word is probed once as written and once joined to the engine's own directory:
  `git log --oneline --graph --decorate origin/main` drops from 24 probes to 12. The
  engine-directory reading skips a word qualified with a drive other than the engine's, such as
  `D:foo`: Windows joins it onto that drive and drops the engine's directory, so the reading only
  repeated the as-written probe of the same path. A bare `alias` and `C:alias` beside an engine on
  `C:` still read against the engine's directory. The as-written reading stays unconditional,
  because a bare name reaches a link in the working directory (`python3 alias`) and a separator
  filter would have stopped gating it. Flags and other non-path words are therefore still probed
  against the working directory, so an unreachable path given as a word can still stall the hook.
  A link invoked with another drive's qualifier (`D:alias` beside an engine on `C:`) still does not
  gate; the other accepted residuals are unchanged.

## [0.35.1] - 2026-09-30

### Changed

- **`safety-model.md` records how the `apply --execute` ask behaves under `bypassPermissions`**
  ([#5609](https://github.com/melodic-software/claude-code-plugins/issues/5609)). A four-part
  verification record states which modes were probed (headless default, `--bg` default, headless
  `bypassPermissions`), which were not (interactive `bypassPermissions`, auto mode, the Windows
  PowerShell tool), and what the official docs and upstream issues say.

## [0.35.0] - 2026-09-30

### Added

- **`handoff-apply`, a Linux route for a standalone Git checkout**
  ([#5178](https://github.com/melodic-software/claude-code-plugins/issues/5178)). For one exact
  approved path, `handoff-apply --execute` re-runs `handoff-verify` in the same process and deletes
  on any `clear` verdict: one that passes every evidence gate, or one where `accept_unpublished` with
  the operator's reason in `vcs-evidence.json` waives the first two, so a contested throwaway
  checkout no longer has to be removed outside the engine. Preview and token apply keep VCS
  protection categorical; the acknowledgement is evaluated only in the handoff verification path.
  The Bash guard asks for the exact `handoff-apply` shape. Windows and macOS keep `handoff-verify`
  and the manual handoff lane.
- **`handoff-apply` is the one lane that removes entries outside the snapshot.** The snapshot
  records a repository's `.git` directory without its descendants, so the engine empties that
  uninventoried metadata fd-relative before removing it. The purge refuses on a mount point at or
  under the metadata directory, on any consumer protection glob match over a live `os.walk`, and on
  a directory it cannot read (fail closed); it requires every directory to stay on the metadata
  directory's device and unlinks links rather than following them. Each child is matched against
  the consumer protection globs again as the purge reaches it. The hard-protection name check
  is not applied to those contents.

### Changed

- **clean docs:** `safety-model.md` carries the `handoff-apply` command block and `SKILL.md` names the Linux
  route in the throwaway-checkout bullet, still telling the operator plainly that unpushed commits
  and untracked or ignored files will be lost. `safety-model.md`, `unsupported-platform-handoff.md`
  and the README no longer imply the acknowledgement has no Linux route, that the guard asks only
  for `apply`, or that the engine removes only snapshot entries.

## [0.34.4] - 2026-09-30

### Fixed

- **`scan --sizes-only` asks the large-scan question and keeps no per-path entries**
  ([#4009](https://github.com/melodic-software/claude-code-plugins/issues/4009)). `--sizes-only`
  no longer skips the `--confirmed-large-scan` gate: a large root without `--max-depth` or the flag
  returns `large-target-confirmation-required`, as an ordinary unbounded walk does, on both the
  plain-target and `--root-children` paths. The walk still enters VCS and protected directories
  (exact totals need it) and now sums sizes straight into the per-child rollup and the target total
  without retaining one entry per path; the empty-directory count stays exact and the
  `empty_directory_paths` sample stays capped and sorted. The payload, `inventory_mode: sizes-only` and
  `rollup_precision` markers are unchanged. The skill, `scan-flags.md`, `safety-model.md`, the README
  and the fan-out worker brief state the gated behavior, superseding the earlier lines below that say
  `--sizes-only` skips the question.

## [0.34.3] - 2026-09-30

### Fixed

- **`/disk-hygiene:clean` docs match the engine**
  ([#5520](https://github.com/melodic-software/claude-code-plugins/issues/5520)). Section 1 says the
  engine creates the run directory instead of telling the agent to create it. The fan-out worker
  brief tells the parent to fill `<hook-python>`, `<engine>`, `<data-root>`, `<run-dir>` and the
  optional `<project-dir>` with literal absolute values, since a worker cannot expand `${...}`
  tokens, and states that `--project-dir` is optional.

## [0.34.2] - 2026-09-30

### Fixed

- **`clean` hints Windows device-name files on Linux.** The baseline policy flags an entry named like a Windows reserved device (`nul`, `con`, `prn`, `aux`, `com1`-`com9`, `lpt1`-`lpt9`, any case, with or without an extension) at confidence ceiling low; the reason says an entry of that name is most likely a redirection artifact. The hints match regular files only and apply on Linux only.
- **`clean` explains a `null` `os_autoclean` recommendation on Linux.** SKILL.md now says it means a tmpfiles.d directory exists, not that a rule covers the temp zone.

## [0.34.1] - 2026-09-30

### Fixed

- **The manual-lane handoff says not to empty the bin after a recycle**
  ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). Step 2 of the
  gated manual lane now says not to empty the Recycle Bin or Trash after a recycle: emptying it
  would make any recycled removal permanent and is the container-wide operation step 3 forbids.

## [0.34.0] - 2026-09-30

### Added

- **`handoff-verify --path` is repeatable.** Pass `--path` once per approved path to report several paths in one call without writing a paths file. Each path gets the same validation as a `--paths` entry, and `--path` stays mutually exclusive with `--paths` in the parser and the guard.
- **The apply and PowerShell deletion prompts list what they will delete.** The exact-engine apply prompt renders the plan's tier, path count, and every path; the PowerShell mutation prompt lists the path-shaped literals its command contains, noting the list may not be every path it acts on. Both prompts escape control characters in the listed text. Text only: every allow and ask verdict is unchanged, and an unreadable plan keeps the generic reason.

### Changed

- **`clean` gotcha: an allow rule cannot remove the deletion prompts.** The deletions are hook `ask` verdicts, which force a prompt, and the engine's read-only calls already get hook `allow`. The unsupported-platform handoff text names the repeatable `--path`.

## [0.33.1] - 2026-09-30

### Fixed

- **PowerShell lane allows engine names in string data.** A here-string body or a quoted argument that only mentions an engine script name (for example a `gh issue create --body` text) no longer trips the engine-invocation deny. Only an invocation position (the command or an interpreter's script argument) counts.

## [0.33.0] - 2026-09-30

### Added

- **Partial totals are labeled** ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)).
  A scan that left any subtree unwalked, and every `--root-children` scan, sets `totals_are_lower_bounds`, and `truncation_reasons`
  maps every unwalked path to `vcs-boundary`, `protected`, `depth-cut`, `scan-error` or
  `root-child-unselected` (a sibling a `--root-children` run left unselected). A directory
  whose scan failed is in `truncation_reasons` and `errors`, not in `truncated_paths`.
- **Bounded empty directories are listed** ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)).
  The snapshot carries up to 200 sorted `empty_directory_paths` with `empty_directory_paths_truncated`.
- **A hint may set `entry_types`** ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)):
  `file`, `directory`, `link` (a symlink or reparse point) or `other`. A hint that sets none matches
  every kind. The overlay schema lists the key, so an overlay that uses it validates.
- **Windows hints** ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233))
  cover a Visual Studio layout cache, Docker `bsdiff` leftovers and Electron updater downloads.
- **A protected shell-folder refusal carries a `hint`**
  ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)) naming which
  targets are allowed.

### Changed

- **The skill states the Windows and macOS outcome up front**
  ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)): a run ends in a
  report plus the `execution-platform-unsupported` handoff.

### Fixed

- **The audit no longer double-counts a standing policy overlay**
  ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)). When the project
  directory is the home directory, the user and project overlay resolve to one file; it now applies
  once and appears once in `policy_sources`.
- **The baseline `*.tmp` and `*.lock` hints no longer match directories**
  ([#5233](https://github.com/melodic-software/claude-code-plugins/issues/5233)), so a directory
  such as `~/.codex/.tmp` is not hinted. They match files and links.

## [0.32.1] - 2026-09-30

### Changed

- **`clean` names the hook note as the one primary source for `hook_python` and `data_root`.** The fallback is the probe: when the note is absent, one bare-python probe is denied, names the interpreter, and the rerun probe supplies `data_root`. `safety-model.md` records that the hook is the chosen delivery path and that the denied probe in the no-hook path is an accepted residual.

## [0.32.0] - 2026-09-30

### Added

- **Virtual-disk images are protected by name**
  ([#5228](https://github.com/melodic-software/claude-code-plugins/issues/5228)). `*.vhd`, `*.vhdx`,
  `*.avhd`, `*.avhdx` (Hyper-V checkpoint disks), `*.vmdk`, `*.vdi`, `*.qcow2`, and `*.img`
  (WSL's `ext4.vhdx` included) are the baseline `disk_image_name_globs`, matched case-insensitively. A matching file carries the `virtual-disk` size qualifier, so
  its bytes leave `target_reclaimable_local_bytes` and the child roll-ups, and `hard_protection`
  reports `virtual-disk`; scan, preview, apply, `handoff-verify`, and the root-children ladder refuse
  it and any candidate that contains one.
- **The volume an attached image backs is reported.** Windows asks `Get-DiskImage` (bounded at 20
  seconds); Linux and WSL read the loop devices' backing files and mounts. An attached image adds
  `attached-virtual-disk:<drive or mountpoint>`; a probe that errors, times out, or has no route adds
  `virtual-disk-attach-unverified` and never reads as detached. Under WSL, which never sees the
  Windows host's attachments, an image with no loop device reads as unverified, not detached.

## [0.31.1] - 2026-09-30

### Fixed

- **The snapshot entry-cap error names the largest top-level children**
  ([#5517](https://github.com/melodic-software/claude-code-plugins/issues/5517)). The error now lists
  the top five top-level children by entry count so far, marks the one still being walked as a lower
  bound, and points at `--sizes-only` and then `--root-children --root-child <name>` or `--max-depth`.

## [0.31.0] - 2026-09-30

### Added

- **Investigated entries are recorded in a catalog**
  ([#4008](https://github.com/melodic-software/claude-code-plugins/issues/4008)). The new
  `catalog` command writes investigated entries, each keyed by scan target, path and identity,
  from a findings file or an operator answers file. The scan only reads the catalog and annotates
  a scan entry that matches a record with `prior_disposition`. An operator's keep answer is stored
  with the record, so a later scan reports the entry's prior conclusion instead of asking again,
  and the report leads with new or changed entries. The catalog is replaced atomically, so an
  interrupted write keeps the previous one. A record with any invalid field value or a subtree the
  scan did not walk is skipped, never treated as a conclusion. The command refuses a snapshot
  whose entries lack a path. The investigation procedure and research escalation are not part of
  this slice.

## [0.30.0] - 2026-09-29

### Added

- **Policy overlay version 2: preselect rules, an age threshold, and an elevation opt-in**
  ([#5229](https://github.com/melodic-software/claude-code-plugins/issues/5229)). A `version: 2`
  overlay accepts `rules`: each names one or more hint ids and ticks matching candidates in the
  approval list (`policy_rule` and `preselected` on the candidate). A tick is a default, not
  approval, and never overrides a blocker or the hint's `confidence_ceiling`. `min_age_days` holds
  the tick for an entry modified inside the window and reports `in_flight_reason`. The `elevation`
  field (`never` by default, or `uac-prompt` on Windows from the user-global file or `--policy`
  only) lets the skill offer an operator-approved elevated re-check for paths contested only for
  `needs-elevation`. The `scan-complete` output carries the effective `elevation`. Version 1 files
  load unchanged, and `reference/policy-overlay.schema.json` describes both versions. The elevation
  lane has not been proven in a Windows UAC pilot.

## [0.29.2] - 2026-09-30

### Fixed

- **Belt lifetime and subagent reach state what a probe showed**
  ([#3856](https://github.com/melodic-software/claude-code-plugins/issues/3856)). The README said docs
  scope a skill hook to the component's lifetime. The hooks page says Claude Code keeps a skill's
  frontmatter hooks for the rest of the session, and a probe on Claude Code 2.1.285 (Linux) confirmed
  the belt denies on turns after the skill's own turn. The same probe ran a subagent's Bash call
  without the belt, so the README and `skills/clean/SKILL.md` now record non-inheritance with that
  basis instead of "inconsistent reach". No behavior changed.

## [0.29.1] - 2026-09-29

### Fixed

- **The PowerShell mutation-word check relieves quoted words only for allow-listed commands.** A deletion word inside a quoted literal (a commit message, a search term, an issue body) no longer prompts when every command head is on the allow-list of commands that never run their string arguments and the line has no comment, subexpression, here-string, backtick, call operator, or member call. Any other line still gets the plain word match. The operator handoff tells operators to pass `gh` bodies with `--body-file` and to prefer single-quoted literals.

## [0.29.0] - 2026-09-29

### Added

- **Protection matches are reported**
  ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). The scan entry,
  the preview candidate, the `handoff-verify` and emptied-container verdicts, and an `apply` skip
  carry `protection_matches`: every covering protection entry as `{glob}` or `{glob, reason}`,
  sorted and deduplicated. The field is absent when nothing matched; the `consumer-protected-path`
  blocker string and `SCHEMA_VERSION` are unchanged.

### Fixed

- **A UNC protection glob is absolute** ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). A glob spelled with a leading double backslash was
  classified as relative, so it matched nothing. The matcher now reads backslashes as separators on
  both glob and path, so a UNC glob covers a UNC path and not a sibling share.
- **`--root-children` keeps the strict ladder on every volume root**
  ([#4221](https://github.com/melodic-software/claude-code-plugins/issues/4221)). On a volume root
  that is not OS-managed (a Windows Dev Drive) the scan fell into the relaxed listing meant for home
  directories and offered `System Volume Information`, `$Recycle.Bin`, hidden and OS-owned names. This
  changes the 0.27.1 behavior on such a root; a target that is not a volume root keeps the relaxed
  directory listing.
- **`/swap.img` is withheld as OS-owned**
  ([#4000](https://github.com/melodic-software/claude-code-plugins/issues/4000)). The Linux OS-owned
  root-file set named only `swapfile` and the `vmlinuz`/`initrd.img` globs.
- **`rollup_precision` reads `partial` when any subtree failed to scan**
  ([#4009](https://github.com/melodic-software/claude-code-plugins/issues/4009)). A `--sizes-only`
  scan with an unreadable directory, a mount-state error or a not-walked entry reported `exact`.
- **Setup and clean wording no longer contradicts itself.** The setup skill said manual handoff
  applies only under `--execute`; it applies after an execution request and explicit approval
  ([#4214](https://github.com/melodic-software/claude-code-plugins/issues/4214)). The clean skill said
  never to delete outside the engine while describing the manual lane; it now says never to delete
  without a clear `handoff-verify` verdict
  ([#4227](https://github.com/melodic-software/claude-code-plugins/issues/4227)).
- **The Stop detector stays silent when the transcript file is missing.** It printed "did not run;
  fail-open" on stderr; it now exits 0 with no output, as it does for a missing `transcript_path`.
  An unexpected exception still prints the fail-open line.

### Changed

- **`node` and bash are declared prerequisites.** Every hook runs `node hooks/exec-bash.mjs`, so
  the README Requirements list Node.js on `PATH` and a bash the launcher can find, and
  `/disk-hygiene:setup check` FAILs when either is missing. The README failure table gains the
  launcher row: the hook fails to launch, the user sees a hook error notice, the guard is not
  enforced, and the model is not told; the Stop detector cannot report it. Setup and the README
  say the launcher also finds bash on `PATH`.
- **The README states the launch form and the volume-root file rule without release history.**

- **`--quiet`, `--root-children`/`--root-child` and `--sizes-only` detail** moved from the `clean`
  skill body into `reference/scan-flags.md`. The skill keeps the parse contract and one line per
  flag; no rule changed.
- **Documentation states current behavior.** `--sizes-only` skips the large-scan question, does not
  stop at VCS or protected directories, and has no entry cap
  ([#4009](https://github.com/melodic-software/claude-code-plugins/issues/4009)). The README, worker
  brief and safety model separate the plugin engine gate (fires in subagents) from the skill belt
  (reach inconsistent, [#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)),
  describe the no-interpreter launcher behavior without history, and qualify the four-gate statements
  with the `accept_unpublished` acknowledgement. The README's "Relationship to other tools" heading is
  restored. The `engine_context.py` and `destructive_guard.py` docstrings match the code.
- **Records repaired.** The safety model and skill body state #3855 as closed, drop recheck triggers
  that can no longer fire, and remove the unsourced settings write-path claim from the
  `extraKnownMarketplaces` record. The standing "ranking stays a model instruction" record for
  [#3858](https://github.com/melodic-software/claude-code-plugins/issues/3858) is removed from
  `SKILL.md` and the safety model; #3858 stays parked (owner decision).
- **Released entries corrected in place.** 0.28.9: "Option A:" relabeled "The recorded decision:".
  0.28.2: version-serialization sentence removed. 0.28.1: added the `kind`, `logical_size`, `mtime`
  and `attributes` fields the entry omitted. 0.27.0: "Volume-root behavior is unchanged" replaced
  with the non-volume scope statement. 0.26.3: version-serialization and operator-park sentences
  removed. 0.28.5: added a line saying the version was never released on its own and its change
  shipped in 0.28.6.

## [0.28.19] - 2026-09-29

### Changed

- **clean tests:** the closed-stderr repair test marks its `os.write(2, b"")` probe with `cant-fail-ok:`, so the can't-fail scanner counts it as a deliberate exemption instead of a zero-assertion finding. Test-only.

## [0.28.18] - 2026-09-29

### Fixed

- **`clean` argument hint covers every flag.** The hint keeps `[--execute]`, `[--max-depth <N>]`, `[--sizes-only]`, and `[--policy <file>]`, and an `[options]` placeholder stands for `--confirmed-large-scan`, `--quiet`, and `--root-children` with `--root-child <name>`. The `**Arguments.**` line leads with the hint and keeps the complete flag list after it.

## [0.28.17] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.28.16] - 2026-09-28

### Fixed

- **The destructive guard accepts read-only heads on Ubuntu 25.10 and later.** There `/usr/bin/ls`, `/usr/bin/[`, and the other coreutils are symlinks into `/usr/lib/cargo/bin/coreutils/` (uutils), which was not a trusted prefix, so every absolute read-only inspection command was denied. `/usr/lib/cargo/bin/coreutils/` is now trusted; the rest of `/usr/lib/cargo/bin/` (which holds a setuid `su`) is not. A head that resolves into a user-writable directory such as `$HOME` or `/tmp` is still denied.

## [0.28.15] - 2026-09-28

### Changed

- **Argument hints** on `clean` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.28.14] - 2026-09-28

### Added

- **`accept_unpublished` acknowledgement for throwaway Git checkouts**
  ([#4227](https://github.com/melodic-software/claude-code-plugins/issues/4227)). A
  `vcs-evidence.json` entry whose path is an exact approved path may carry
  `"accept_unpublished": true` with a `reason`. `handoff-verify` then waives the empty-status and
  heads-on-remote gates for that repository only, so a local repository with no remote and
  untracked files can verify `clear`. The stash gate and every link, mount, handle, identity, and
  descendant check still apply, and the verdict lists the acknowledgement and its reason. The skill
  now requires `handoff-verify` before deleting a checkout the operator overrode, never an
  out-of-engine deletion, and a warning that unpushed and untracked content will be lost.

## [0.28.13] - 2026-09-28

### Added

- **Consumer protection globs accept an absolute path and `{glob, reason}` objects**
  ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). A relative glob
  still matches a path relative to the scan target. A glob that starts with `/` or a drive letter
  matches the absolute path, so a standing overlay can protect a tree regardless of which parent
  is scanned; a backslash spelling such as `C:\Legal\**` also matches. Object entries store an optional `reason`; matching uses the `glob` field. Scan,
  preview, verify, and apply share one matcher. No schema bump: protection can only keep more.

### Changed

- **The skill-frontmatter belt does not reach subagents** ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). SKILL.md records the observed non-inheritance. Enforcing "workers return evidence only" in a hook that fires for subagents is parked: a new hook surface, not a sentence. Recheck when the hooks page documents subagent inheritance.
- **SKILL.md names the Bash supporting allowlist** ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). Absolute-path `[`, `basename`, `dirname`, `du`, `file`, `find`, `ls`, `pwd`, `stat`, `test` are admitted; engine-gate mode answers them with `ask`. The denial text is the source if the list and the guard diverge.

### Fixed

- **Test wrappers convert the suite path with `cygpath -m` when that tool exists** ([#4228](https://github.com/melodic-software/claude-code-plugins/issues/4228)). Under Git Bash a native Windows Python treated an MSYS path as a dotted module name (`ValueError: Empty module name`). `test_wrapper::python_file_to` in `scripts/test-wrapper-lib.sh` is the conversion.

## [0.28.12] - 2026-09-28

### Changed

- **The manual handoff says what a run-directory write costs (part of #4225).**
  `reference/unsupported-platform-handoff.md` step 1 now states that `<run-dir>` sits under
  `~/.claude`, a protected directory. A Write of `handoff-paths.json` or `vcs-evidence.json`
  therefore prompts in `default` and `acceptEdits`, goes to the classifier in `auto`, and is denied
  in `dontAsk`, and no allow rule pre-approves it. It also states that the prompt's session-wide
  "edit files in its ~/.claude folder" option covers every later `~/.claude/` write, not just this
  run, and that the evidence-file exception is unavailable in `dontAsk`. The engine-side fix, where
  the engine persists its own artifacts, stays open in #4225.

## [0.28.11] - 2026-09-28

### Added

- **`scan` flags home-root `*.py` files that shadow a standard-library module** ([#4217](https://github.com/melodic-software/claude-code-plugins/issues/4217)). A loose `~/gettext.py` shadowed stdlib `gettext` for Python started from the home directory, and the engine hinted only the `__pycache__` it kept rebuilding. The snapshot and stdout, including `--quiet`, now carry `stdlib_shadowing`, one row per home-root file whose stem is in the interpreter's `sys.stdlib_module_names` but not `sys.builtin_module_names` (a symlinked source counts; the match is case-insensitive on Windows), with the sibling `bytecode_cache` when that cache holds its `.pyc`. The file's entry gains a `stdlib-module-shadow` advisory, and the home-root `__pycache__` entry gains `bytecode_sources` naming the module each `.pyc` was compiled from, read with one directory listing even when a depth cut left the cache unwalked. The advisory is not a hint: it adds no tier and no eligibility.

## [0.28.10] - 2026-09-28

### Fixed

- **`os_autoclean.recommendation` acts on a large Windows temp directory** ([#4010](https://github.com/melodic-software/claude-code-plugins/issues/4010)). It stayed `null` whenever Storage Sense was enabled on a schedule, even with 7.0 GB standing in `AppData\Local\Temp`. The advisory now sums the temp directory's regular-file sizes in a read-only walk that follows no links, skips cloud placeholders, and stops after 100,000 entries, and reports that as `temp_zone`. At or above the new baseline-policy value `os_temp_recommendation_threshold_bytes` (1 GiB), it recommends running Storage Sense now when it is on, turning on temporary-files cleanup when only that is off, or enabling it with a note that a manual run is available either way. The text quotes the detected on/off state, schedule, and scope. Below the threshold the recommendation is `null` whatever the configuration. When a capped walk stays below the threshold, the size proves nothing, and the configuration-only recommendation applies as before. The advisory runs nothing and changes nothing about engine eligibility. systemd-tmpfiles is unchanged.

## [0.28.9] - 2026-09-28

### Changed

- **No disk-full emergency lane; every pass stays a cautious tidiness pass**
  ([#3855](https://github.com/melodic-software/claude-code-plugins/issues/3855)). The recorded decision:
  none of the three rules (tidiness-over-bytes, one-tier preview-and-approval,
  patterns-are-hints) yields under pressure, and regenerable-at-a-cost is not an engine
  signal. Changing nothing is the recorded answer, so the next audit does not re-file it.

## [0.28.8] - 2026-09-28

### Changed

- **The belt's last env-derived data-root channels are closed** ([#4669](https://github.com/melodic-software/claude-code-plugins/issues/4669)). `CLAUDE_PLUGIN_DATA` is never a data-root channel: the engine requires `--data-root`, the guard no longer reads the variable, and a `--plugin-dir` session with no cache layout and no `known_marketplaces.json` proof fails closed. The no-authority denial names the recovery as a marketplace install or `claude plugin marketplace add <checkout>`, not a launch-shell export. `engine_context.py` names the channel that supplied `data_root`. User-scope `extraKnownMarketplaces` is declined: the settings-reference key is Any-file, its purpose is repo-or-org registration, and a `directory` source is development-only. A paid probe of whether a launch-shell export reaches a skill-frontmatter hook was not run; the recovery hint matches that decision.

## [0.28.7] - 2026-09-28

### Removed

- **The baseline `pulumi-writability-probe` hint (`.pulumi-write-test-*`)** ([#3860](https://github.com/melodic-software/claude-code-plugins/issues/3860)). The probe sits in Pulumi's managed state, which the engine never makes eligible, so the hint told operators to look for residue the plugin would only hand off. Managed state stays excluded, and the safety model records why, so the hint is not re-added without the gated managed-state lane tracked in [#4006](https://github.com/melodic-software/claude-code-plugins/issues/4006).

## [0.28.6] - 2026-09-28

### Fixed

- The `clean` skill's frontmatter `args` is a YAML sequence. A single-quoted JSON string is one argument, so the belt would not have received `exec-bash.mjs` and `run-python-hook.sh` as separate argv entries ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)).

## [0.28.5] - 2026-09-28

This version was never released on its own: its change shipped in 0.28.6, together with the 0.28.6 fix.

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.28.2] - 2026-09-28

### Changed

- **macOS engine execution stays behind the platform-name gate**
  ([#3857](https://github.com/melodic-software/claude-code-plugins/issues/3857)). The #1116
  reversal trigger has not fired. The safety model quotes it and records the four-part
  2026-09-28 re-affirmation. Per-primitive re-gating is a new design question. No code
  change.

## [0.28.1] - 2026-09-28

### Changed

- **`--root-children` admits regular files through the same ladder as directories**
  ([#4000](https://github.com/melodic-software/claude-code-plugins/issues/4000)). This supersedes
  #2588 criterion 2 ("the volume root's own files are never inventoried"). On an OS-managed
  volume root, regular files are admitted and non-regular types fall to
  `not-regular-file-or-directory`. On any other target, files stay `not-a-directory`. A per-platform OS-owned file
  name set withholds `pagefile.sys` / `/swapfile` / `vmlinuz*` and kin. Stdout groups
  `root_children_skipped` by reason with counts; `empty_file_count` sits beside
  `empty_directory_count` on every scan. Each `root_children` listing row carries `kind`,
  `logical_size` and `mtime`, plus `attributes` on Windows; a row whose `lstat`
  fails carries none of them. When `Users`/`home` is withheld, the note names the current user's
  home as a separate target.

## [0.28.0] - 2026-09-28

### Added

- **`scan --sizes-only` for exact subtree sizing**
  ([#4009](https://github.com/melodic-software/claude-code-plugins/issues/4009)). Full walk with no
  per-entry inventory, no inventory entry cap, and `rollup_precision` marking exact vs partial output.
- **Fan-out worker brief** at `skills/clean/reference/fan-out-worker-brief.md` (Bash contract, scan
  templates, evidence-only rules).

## [0.27.1] - 2026-09-28

### Added

- **`--root-children` inventories approved children of any target, not only an OS-managed volume
  root** ([#4221](https://github.com/melodic-software/claude-code-plugins/issues/4221)). A depth-1
  home audit left every approved directory `truncated-not-inventoried`, and a deeper whole-home
  walk hit the 250,000-entry cap. The same `--root-child` selection that already bounded an
  OS-managed volume root now re-inventories those named immediate children into one snapshot,
  paths relative to the original target. On a non-OS target, hidden directories (`.dotnet`,
  `AppData`) stay selectable; the volume-root OS-owned / hidden / system ladder still applies
  only at an OS-managed volume root. An OS-managed path that is not a volume root is still
  refused.

## [0.27.0] - 2026-09-28

### Added

- **`--root-children` on non-volume targets (home fan-out)**
  ([#4221](https://github.com/melodic-software/claude-code-plugins/issues/4221)). After a bounded
  depth-1 home audit, re-run against the home path with `--root-children` and explicit
  `--root-child` names to fully inventory approved top-level directories into one snapshot without
  walking the whole home. On a non-volume target only directories are admitted; hidden and volume-OS-named
  directories stay selectable there.

## [0.26.4] - 2026-09-28

### Fixed

- **`guard_launch_monitor.py` no longer exits 1 with empty stderr** ([#3713](https://github.com/melodic-software/claude-code-plugins/issues/3713)). A hard error in the Stop detector used to become a second `hook_non_blocking_error` with no hook text. `main` now catches `SystemExit` other than 0 and `BaseException`, writes one stderr line (`disk-hygiene guard-launch-monitor: did not run …; fail-open`), and returns 0. `SystemExit(0)` is re-raised so `raise SystemExit(main())` still works.

## [0.26.3] - 2026-09-28

### Changed

- **Ranking signals stay a model instruction, not an engine primitive**
  ([#3858](https://github.com/melodic-software/claude-code-plugins/issues/3858)). The
  provenance mandate (tier, location sensitivity, provenance strength over byte totals)
  stays in the skill body. No coded ranker on the destructive surface.

## [0.26.0] - 2026-09-28

### Changed

- **A guard that could not run no longer looks like a guard that ran and allowed**
  ([#3861](https://github.com/melodic-software/claude-code-plugins/issues/3861)). When no Python 3
  resolves on the launcher's ladder, every guard row exited 0 with no output, which Claude Code
  reads as approval, and only the Stop detector reported it, after the fact. The launcher now answers
  on the call itself, following the guard watchdog's "could not decide" rule. The skill belt denies
  every call (exit 2). The plugin-level gate denies any payload naming `hygiene.py` or carrying
  nothing. The `/disk-hygiene:clean` expansion is blocked, so the belt never loads.
- **One fail-open is kept, on purpose, and it is announced.** Commands on the plugin-level gate
  that name no engine script proceed unchecked, with a `systemMessage` and `additionalContext`
  notice once per session. The guard would have deferred on those commands. An `ask`, which the
  watchdog uses for a transient stall, would prompt on every `PowerShell(*& $*)` call on a host
  that has no Python. The README tabulates each surface. The Stop detector stays as the
  end-of-turn backstop, and its message now summarizes what the calls reported.

## [0.25.4] - 2026-09-28

### Fixed

- **`preview` and `handoff-verify` no longer flap `drifted`/`clear` on an unchanged directory.** Their shared comparator compared a directory's `st_size`, which NTFS reports as the index allocation on one call and 0 on the next, so an untouched empty directory recorded at 4096 bytes alternated between verdicts. A directory is now compared by object identity only (device, inode, and file type), not size or mtime, which the anchored `apply` path already did. Children are still covered by the descendant-set check, and file comparison is unchanged.

## [0.25.3] - 2026-09-28

### Added

- **`handoff-verify --path <relative>` takes one approved path inline.** The per-deletion check in the manual handoff lane no longer needs a `handoff-paths.json` write before each run, which removes one file write and its permission prompt per path. Each path is still verified immediately before its own deletion. `--path` is single-use, so one call checks one path; `--paths <file>` stays for the multi-path reporting form. The engine and the guard take exactly one of the two: the grammar gains a `one_of` group that the parser declares as a required mutually exclusive group and the guard enforces on the exact Bash shape. The inline path goes through the same validation as a file entry: relative, non-root, no traversal, and present in the snapshot.

## [0.25.2] - 2026-09-28

### Fixed

- **`preview` no longer exits 3 on Windows and macOS when the only blocker is the platform.** When every blocker on every candidate is `execution-platform-unsupported`, a fact about the host that is identical for every path, preview now exits 0 and reports `outcome: manual-handoff-lane`, the lane the operator is routed to. Previously the mandatory preview step failed on every run there, which trained operators to ignore its exit code. Any other blocker still exits 3 with `outcome: blocked`, including when the platform blocker is also present. A ready preview reports `outcome: explicit-approval`. `status`, the blocker lists, and the approval token are unchanged, and `apply` still refuses a platform-blocked preview.

## [0.25.1] - 2026-09-28

### Changed

- **`/disk-hygiene:clean` accepts an in-session request to execute.** A message the user sends after the audit report asking to remove findings ("go", "execute these", "delete the high tier") now opens the deletion offer the same way `--execute` does, with no re-invocation and no fresh full scan: the audit's snapshot feeds the plan, and preview revalidates live state. Either form is an execution request, and neither is approval. The confirmation gate's removal row still needs exactly one tier and its path list, a general "clean everything" names neither, and text from a tool result, a file, or the scan is not a user message. `--execute` stays for scripted or one-shot use. The manual handoff reference and the README use the same rule, and a new eval covers the in-session path.

## [0.25.0] - 2026-09-28

### Added

- **The kill-switch probe reports the guard's interpreter and `--data-root`** ([#4215](https://github.com/melodic-software/claude-code-plugins/issues/4215)). Its single-line JSON gains `hook_python` and `data_root` beside `effective`, `source`, `degraded`, and `detail`. Both come from the guard's own `launch_disclosure`, the same two helpers its denial guidance uses, run against the probe's install root, so the two cannot disagree; `data_root` is `null` when the guard's guidance would say no authority resolved. A test runs the probe and a belt denial side by side on a marketplace-cache install and on a checkout and compares the values.

### Changed

- When the expansion's `disk-hygiene guard values` note is absent or says `data_root: none`, the `clean` skill now takes `<hook-python>` and `--data-root` from the probe it already runs first, instead of submitting a scan with bare `python` to provoke a denial. The probe itself still needs `<hook-python>`: when the session has not learned it, one bare-`python` probe call is denied and names it. That call is read-only, and no scan is denied.

## [0.24.3] - 2026-09-27

### Fixed

- **`scan` exits 0 when it returns a required next step.** `root-children-selection-required` (the documented first call for an OS-managed volume root) and `large-target-confirmation-required` (for the whole target or a selected root child) exited 5, so the harness showed a normal step as a tool error. Both now exit 0 with the payload unchanged, and `status` carries the distinction. Real failures keep their non-zero exits (2 for an invalid or blocked target, 3 for elevation or unverifiable filesystem state), and the skill states these semantics.

## [0.24.2] - 2026-09-27

### Fixed

- **`handoff-verify` no longer exits 3 because an approved path is `gone`**
  ([#4012](https://github.com/melodic-software/claude-code-plugins/issues/4012)). The manual lane
  verifies one path, deletes it, then verifies the next, so from the second round on at least one
  approved path reads `gone` and every round after the first exited 3 while every verdict was
  correct. It now exits 0 when every approved path is `clear` or `gone`, and 3 when any is `drifted`
  or `contested`, even alongside `gone` paths. The verdicts, `clear` and `not_clear` are unchanged
  (`not_clear` still counts `gone`), and the `note` field and the handoff reference say so.

## [0.24.1] - 2026-09-27

### Fixed

- **`scan --quiet` prints `truncated_paths` as a count.** Under `--quiet` the stdout payload carries the number of truncated paths instead of the list, which ran to about 140 lines on a depth-2 home scan. The count is present at zero, so a clean scan is distinguishable from a suppressed list. The snapshot file keeps the full list in both modes, and output without `--quiet` is unchanged. Both quiet notes name the change, and `SKILL.md` and the safety model say where the list lives (#4013).

## [0.24.0] - 2026-09-27

### Added

- **`/disk-hygiene:clean` no longer opens with a deliberately denied tool call.** A new `UserPromptExpansion` hook, matching `disk-hygiene:clean$`, runs `skills/clean/scripts/engine_context.py` through the same launcher and with the same `--plugin-root` argument as the skill guard, and hands the skill the guard's absolute interpreter (`hook_python`) and authorized `--data-root` (`data_root`) as context before the skill loads. The skill uses them from the first call. The guard still judges every call, and when the note is absent or says `data_root: none` the skill falls back to the denial route as before.

## [0.23.17] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.23.16] - 2026-09-27

### Security

- **An exact engine call must now carry the authorized `--data-root`.** The belt and the engine gate deny a `scan`, `preview`, `handoff-verify`, or `apply` that omits it, even when every other word is exact; `apply` is denied, not asked. Without the flag the engine falls back to the raw `CLAUDE_PLUGIN_DATA` value, which a repository `env` block can set, so the stronger channels were bypassed. With no authority resolved, no engine call is admitted; previously a read-only call without the flag still was. Calls that carry the authorized `--data-root` get the same verdicts as before.
- The `CLAUDE_PLUGIN_DATA` env channel ignores the literal, unsubstituted `${CLAUDE_PLUGIN_DATA}` value, as the other channels already did. No channel's authority widened; the env channel stays the last resort.

### Changed

- **New belt tests pin the data-root precedence against a conflicting `CLAUDE_PLUGIN_DATA`.** With the env value set to a different directory, the belt denies an exact `scan --data-root` at the env root and allows it at the derived root, on both a directory-marketplace install and a cache-layout install. On the directory install the decision log lands at the derived root. A control run without the directory proof shows the env value does reach the guard.
- New tests pin that a changed `known_marketplaces.json` shape (a versioned `{"version": 2, "marketplaces": {...}}` wrapper, or an entry with only `source.path` and no `installLocation`) yields no authority with the env unset, so the belt denies the scan; with the env set it falls back to the env value, the behavior before 0.23.15.
- The `clean` skill's ownership triage is done when each of the five questions has an evidence-backed answer or is recorded as unknown. An unknown owner or work-product answer rules out High; an unknown work-product answer keeps the entry at Low.
- A `clean` report finding is complete only with all six fields; one with name-only provenance is Low.

## [0.23.15] - 2026-09-24

### Fixed

- **The `clean` belt no longer denies every engine call on a local-directory marketplace install.** A plugin loaded in place from a local-directory marketplace gets a `${CLAUDE_PLUGIN_ROOT}` that is its source checkout, with no `plugins/cache` segment, so the belt resolved no data root and denied the skill's exact scan, preview, and apply for the rest of the session. The guard now proves such an install against `<config>/plugins/known_marketplaces.json` and the marketplace's own `marketplace.json` and `plugin.json`, and builds the data root only from `<config>` plus the sanitized `disk-hygiene@<marketplace>` id; the marketplace entry must be named `disk-hygiene`. Any unproven step still fails closed.
- `<config>` is `<account home>/.claude`, with the home read from the OS account record (`pwd` on POSIX, the Profile known folder on Windows), never from `HOME`, `USERPROFILE`, or `CLAUDE_CONFIG_DIR`, which a repo `env` block can set. A `--plugin-dir` session has no derived authority unless its root lies inside a registered directory marketplace, where it derives that marketplace's canonical data root. A config relocated with `CLAUDE_CONFIG_DIR` derives authority only if the account home's `.claude` still lists the marketplace, and then only inside `<home>/.claude/plugins/data/`.
- Data-root precedence is `--authorized-data-root`, the cache layout, the directory marketplace, then `CLAUDE_PLUGIN_DATA`, so on a directory install a differing environment value no longer wins.
- The no-authority denial now names the recovery: start Claude Code from a shell with `CLAUDE_PLUGIN_DATA` set to `<config>/plugins/data/<name>-<marketplace>`.

### Security

- The kill switch is now read on a directory install: the same proof locates `<config>/settings.json`, so a configured `disk_hygiene_enabled: false` denies `apply` there. The read matches any `disk-hygiene` `pluginConfigs` key, as broad as the managed read was before, so a managed `false` keyed to another marketplace still disables.

## [0.23.14] - 2026-09-23

### Changed

- **The `Stop` guard-launch monitor costs less per turn (#4416).** Measured under bash on Windows, one `bash -c` per fire with the harness `Stop` payload, 20 interleaved runs, two passes, p50: the skipped path went from 108 / 68 ms to 71 / 49 ms against a no-op `bash -c` floor of 35 / 23 ms; the run path on a 10 MB transcript with one line appended per turn went from 297 / 241 ms to 199 / 156 ms.
- Every `hooks.json` row and the `clean` skill's frontmatter belt now read `bash "${CLAUDE_PLUGIN_ROOT}"/hooks/run-python-hook.sh ...`, so no `env` process runs for the launcher's `#!/usr/bin/env bash` shebang. The rows stay in shell form: the Git Bash running the string looks `bash` up on its own PATH, the same lookup `env` did. The WSL `System32\bash.exe` hazard applies to exec form only.
- The interpreter cache no longer compares `PATH` verbatim. fnm puts a per-shell `fnm_multishells/<pid>_<ts>` directory on `PATH`, so every new shell missed the cache and re-probed Python. The record (schema 2) now keeps, for each name resolution tried, the path bash's own `hash` lookup found; the hot path repeats that builtin lookup and hits when the same files win. A different or missing `python3`, a lookup file newer than the record, or a removed interpreter re-probes.
- The cache now stores the probe's `sys.executable`, not the file `PATH` found, so a uv trampoline or version-manager shim no longer spends a second process on every launch. The probe writes that path as filesystem-encoded bytes, so an interpreter under a directory outside the Windows ANSI code page still resolves. The `py -3` branch probes in one spawn instead of two, and the path it reports must pass the same executable, non-empty and interpreter-name checks as the other branches. The launcher runs `set -h`, so a `BASH_ENV` that turned command hashing off cannot blind the lookups.
- The monitor reads the transcript incrementally: a per-session cursor (`<data root>/guard-launch-monitor/<session>.cursor`, holding `b<offset>` and the transcript path) records how far a clean scan got, and the next `Stop` reads only the bytes appended since. The first scan of a session reads the whole file, as before, so a failure anywhere still warns (#1514). A missing, malformed or legacy cursor, a different transcript path, a shorter file, or no newline before the offset falls back to that whole-file scan. The cursor stops before an unterminated final line and advances only past a scan that found no failure, so a warning whose marker could not be written repeats with the same count, as before. Lines without `hook_non_blocking_error` skip the JSON parse. The `systemMessage` text for the same records is unchanged. The module docstring no longer claims an O(cap) tail read, which the head-plus-tail read had not been since #1514.
- Cursor files, like the markers, are never removed; the data root gains one small file per session that launched a guard.

## [0.23.13] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.23.12]

### Changed

- **The `Stop` guard-launch monitor no longer starts Python in a session that launched no guard.** The engine-gate rows are `if`-gated on the engine's file name, so most sessions never run `destructive_guard.py` at all, yet the monitor started a whole interpreter every turn to discover that from the transcript. `Stop` rows accept neither `matcher` nor `if`, so the gate lives in `hooks/run-python-hook.sh`, which grows three optional leading flags: `--marker-root <dir>`, `--launch-marker <subdir>` (write `<root>/<subdir>/<session>.launched` before exec'ing Python) and `--skip-unless-marker <subdir>` (exit 0 without exec'ing when a candidate marker directory exists and none of them holds that file). Process creations per `Stop` on Windows, measured with a job-object census at n=5: 5 before, 3 with no marker, and still 5 with one present, against a 1-creation harness floor; wall clock 271 ms to 120 ms on the skipped path. The engine-gate row pays nothing for the marker after the first launch in a plugin data root, which spends one `mkdir`.
- Marker semantics: the marker is per session and is never removed, so a data root accumulates one empty file per session that launched a guard, and no retention sweep collects them; a session whose guard rows never fired is skipped by design; the marker is written before the interpreter is resolved, so a guard that launches and dies, the failure the monitor exists to report, still leaves it. With a marker present the monitor's `systemMessage` and its `guard-decisions` record are byte-identical to before. A skipped turn emits no telemetry envelope at all, where it previously emitted an `ok` one.
- The `Stop` gate fails open on the half it can detect: it skips only when at least one candidate marker directory exists and holds no marker for the session, so a launch whose `mkdir` failed for both roots leaves nothing and every later `Stop` runs the monitor as it did before the flags. The cost is that the skip is inert in a plugin data root where no guard has ever launched, until the first launch spends its `mkdir`: 5 creations with no candidate directory, 3 with an empty one, 5 with a marker present. The residual it cannot detect: a candidate directory that exists while the marker file itself could not be written (a full disk, a permission denial on the file alone) still silences the monitor for that session, because that file is the only channel between the launch row and the `Stop` row.

## [0.23.11]

### Changed

- The four disk-hygiene Python test wrappers parse the MIN_PYTHON floor, build the floor probe and pick an interpreter through one sourced test-wrapper library instead of four inline copies. Skip messages, argv and exit codes are unchanged.

## [0.23.10]

### Changed

- Settle destructive-guard verdicts through one helper, share the handle-contest and accepted-path overlap checks and the scan-complete payload in the clean engine, inline the monitor tail read and lowercase the launcher path in bash (behavior unchanged).

## [0.23.9]

### Changed

- setup skill: python3_alias_probe.py reports a stat failure through one call that varies only the detail text, and the kill-switch probe suite writes its toggle settings through one helper. Output byte-identical.

## [0.23.8]

### Changed

- killswitch_config.py builds its kill-switch probe reports through two shared wrappers and two sentence constants instead of nine hand-repeated strings; hook_telemetry.py's absolute-sink predicate returns its comparison directly; test_guard_decision_log.py shares its owner-only permission assertion. No behavior change.

## [0.23.7]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.23.6]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose, including the clean skill's safety model, are rewritten as a comma, a period, a colon
  where a definition or list follows, or a restructured sentence. No safety rule, protected path,
  or deletion precondition changed: every "denied", "fails closed", "never", "only", flag name, and
  verdict token keeps its meaning.
- **Reflexive `load-bearing` and `seam` become the concrete thing each stood for**, including "the
  gluing defect" and "the identical unsealed input channel" in the released entries that describe
  them.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on. The README's generated options block keeps its existing ignore marker: that
  prose belongs to the generator, not the output.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.21.0]`, `[0.20.35]`, `[0.20.31]`, `[0.20.19]`, `[0.20.18]`, `[0.20.15]`, `[0.20.14]`,
  `[0.20.13]`, `[0.20.11]`, `[0.20.10]`, `[0.20.8]`, `[0.20.7]`, `[0.20.6]`, `[0.20.5]`,
  `[0.20.4]`, `[0.20.3]`, `[0.20.1]`, `[0.18.0]`, `[0.17.11]`, `[0.17.9]`, `[0.17.8]`, `[0.17.6]`,
  `[0.17.1]`, `[0.17.0]`, `[0.16.0]`, `[0.15.0]`, `[0.13.0]`, `[0.12.0]`, `[0.11.0]`, `[0.10.2]`,
  `[0.10.1]`, `[0.10.0]`, `[0.9.7]`, `[0.9.6]`, `[0.9.5]`, `[0.9.4]`, `[0.9.3]`, `[0.9.2]`,
  `[0.9.1]`, `[0.9.0]`, `[0.8.3]`, `[0.8.2]`, `[0.8.1]`, `[0.8.0]`, `[0.7.3]`, `[0.7.2]`,
  `[0.7.1]`, `[0.7.0]`, `[0.6.5]`, `[0.6.4]`, `[0.6.3]`, `[0.6.2]`, `[0.6.1]`, `[0.6.0]`,
  `[0.4.7]`, `[0.4.6]`, `[0.4.5]`, `[0.4.4]`, `[0.4.3]`, and `[0.4.1]`. Wording only; every entry's
  facts are unchanged.

## [0.23.5]

### Changed

- **The engine's invocation grammar is declared once and consumed by both the
  parser and the guard.** The set of subcommands and tiers lived twice: the
  argument parser built one copy and the destructive guard hand-wrote another
  to validate against. They could disagree, and only a reader comparing the two
  would notice. The grammar is now stated in one module that the parser is
  built from and the guard validates against, so a subcommand cannot exist in
  one and be missing from the other.

## [0.23.4]

### Fixed

- **Bash denial text names the guard that issued it (#3348).** The always-on engine
  gate and the session belt previously shared one `_bash_denial_guidance` body, so a
  session that never invoked `/disk-hygiene:clean` was told its Bash lane was
  restricted to the skill's scan/preview/handoff-verify/apply shapes. Each mode now
  explains its own scope: the engine gate says this invocation is gated and the rest
  of the Bash lane is unaffected; the belt says the skill was invoked, that the belt
  persists until the session ends, and names recovery as a new session). Skill
  frontmatter hooks stay registered for the rest of the session and plugin hooks
  run inside subagents, so the belt is not a subagent-escape hatch. Allow/deny
  decisions and the classifier allow-list disclosure are unchanged.

## [0.23.3]

### Changed

- Hook prompt text: drop the undated sibling-guard verification claim from the guard-launch-monitor warning (prompt-audit follow-up F2)
- Dated the four harness-version claims in the clean skill and its safety model with a basis, a verification date, and a recheck trigger (prompt-audit follow-up F6)
- Give the guard-launch-monitor telemetry-sink tests a sink Windows can execute, so the two cases exercise dispatch instead of timing out (prompt-audit follow-up F10)
- Hold the os-managed root-children preview case to the same platform-gate mock its siblings use, and compare the stash duplicate at its resolved spelling, so both pass off Linux (prompt-audit follow-up F10)

## [0.23.2]

### Added

- **`handoff-verify` names emptied containers in the same round.** After the approved-path
  verdicts, it reuses the apply lane's bottom-up `removal_sort_key` to decide which inventoried
  directories the settled removals (`clear` or `gone`) leave empty, then runs each through the
  same categorical checks and reports them under `emptied_containers` (deepest first) with
  `removable_emptied_containers` counting the `clear` ones. Verification still mutates nothing.
  The approved paths' `clear`/`not_clear` counters, and the CLI exit code they drive, are
  unchanged. A cascade that used to cost a second full scan for one empty directory is now
  named completely in one round. Refs #3859.

### Fixed

- **A later re-verify after a verify-one-delete-one step is not drift.** Apply refuses to
  `rmdir` a directory only when `scandir` still finds an occupant. The container check therefore
  compares only the surplus (live children the snapshot did not record). Missing inventoried
  children are the settled removals progressing; a replaced inventoried child fails its own
  approved-path verdict and stays out of the settled set, so it cannot empty the container.
- **Approved paths are revalidated after container probes.** Container walks and handle
  checks can outlast a concurrent same-name replacement of an approved path, and the
  container surplus-name check does not see that replacement. When any emptied container is
  named, `handoff-verify` reruns the approved-path checks and recomputes containers from
  the post-revalidation settled set, so a stale `clear` is not emitted.
- **Windows handle probes skip descendants that are already gone.** After verify-one-delete-one,
  `expected_paths` still names settled missing children; `CreateFileW(..., OPEN_EXISTING)`
  on those returns ERROR_FILE_NOT_FOUND and would make the emptied container
  `handle-state-unverified`. The container probe now walks the live descendant set.

## [0.23.1]

### Changed

- **The PowerShell engine-gate entry carries `if` filters, matching the Bash entry's
  `Bash(*hygiene.py*)`.** Every PowerShell tool call in every session was still launching the
  guard to be told it was irrelevant: on a warm interpreter cache that is four `execve` calls
  (`bash -c`, the launcher through its `env` shebang, bash, the interpreter) and a 106 KB module
  import, counted with `strace -f`. The harness now evaluates the filters before spawning
  anything, so a PowerShell call that does not name the engine and does not invoke an interpreter
  or call-operator through a variable costs this plugin no process. The 0.21.4 note that a
  PowerShell filter "must match every subcommand of a compound command" described allow rules,
  not `if`: the harness evaluates `if` through the tool's own permission matcher, and the
  PowerShell tool's parses the command AST and runs the hook when any statement, pipeline
  element or nested command matches (verified in Claude Code 2.1.258's
  `preparePermissionMatcher`: `some` over every collected command, case-insensitive glob; an
  unparsable command runs the hook). A mixed line such as `Get-Date; python hygiene.py`
  therefore still reaches the guard and is still denied on the PowerShell lane, as are the `|`,
  `&&`, newline, CR LF and U+2028 forms. The assignment
  `$script = '.../hygiene.py'; python $script scan` is the shape a single
  `PowerShell(*hygiene.py*)` filter misses: the matcher evaluates collected command nodes, so
  the literal path lives in the assignment and is not part of the later `python $script`
  command. Sibling filters `PowerShell(*python*$*)` and `PowerShell(*& $*)` keep that
  invocation, and the call-operator form `& $script`, on the guard. No allow/deny decision
  changes for a call that reaches the guard. Residuals the filters still cannot see: an engine
  reached without its file name in any command node and without an interpreter or call-operator
  variable (a symlink or hard link under another name, a Win32 8.3 short name), which the Bash
  lane has accepted since 0.21.4; text the PowerShell parser assigns to no command (a comment
  naming the engine). The launcher's contract suite gains a kernel-level spawn census
  (`strace -f`, skipped where unavailable). The README's hook-budget accounting records the
  before and after census.

## [0.23.0]

### Added

- **Guard decisions are recorded locally, with no configuration.** `lib/guard_decision_log.py`
  appends one JSON object per line to `<plugin data root>/guard-decisions/decisions.jsonl` every
  time the guard reaches a verdict. Each line carries the timestamp, the decision, the rule that
  fired, the tool, the registration mode, the command that drove it, and the reason the host was
  given, so a denial explains itself from the record alone rather than by reproducing it. Before
  this, decisions left the process only through `HOOK_TELEMETRY_SINK`, which is inert unless an
  environment variable names an executable, so on an ordinary install every decision was discarded
  as it was made.
- **Command text is omitted on the catch-all arms, and remaining text is secret-scrubbed.** A
  PowerShell `none` record (belt mode, no flagged spelling) and a Bash deny-by-default
  (`not-exact-engine-command`) persist `command_chars` rather than the command. Other
  `command`/`reason` fields are shape-scrubbed (tokens, bearer headers, `SECRET`/`KEY`/`TOKEN`/
  `PASSWORD` assignments including `$env:...`) before the 400-character clip.
- **Owner-only files.** The log directory is `0700` and the live file `0600`, reapplied on every
  write so a leftover world-readable file is tightened.
- **The record distinguishes allowed, denied, and did-not-run.** `guard_launch_monitor.py` writes
  the third state when it detects a `hook_non_blocking_error` for the guard: a hook that never
  launched cannot record its own absence, so the detector that already finds it now leaves the
  evidence behind. A PowerShell call the guard adjudicated without issuing a decision is recorded
  as `none`, which is not the same event as an absent record.
- **Bounded by rotation, not by advice.** The live file is retired to `decisions.previous.jsonl`
  once it reaches 1 MiB, so the record occupies at most about 2 MiB forever with no operator
  pruning. The bound is checked from the offset the append already returns, so it costs no extra
  syscall. Command and reason fields are clipped to 400 characters, which keeps a record a record
  of the decision rather than a copy of the payload, and keeps every line short enough that
  concurrent hook processes appending to the same file do not interleave.
- Set `DISK_HYGIENE_GUARD_DECISION_LOG` to `0`, `off`, `false`, or `no` to turn the record off. It
  is opt-out, not opt-in: any other value, including an absent one, records.

### Changed

- The existing `HOOK_TELEMETRY_SINK` channel is untouched. A configured sink receives exactly the
  envelopes it received before, with the same fields.
- Measured cost on the hook path, per the hook-budget convention: the always-on defer branch (a
  Bash command that does not name the engine) writes nothing and is unchanged. On a branch that
  does reach a decision the process and exec census is identical to before, one `execve` and one
  thread clone, and the record costs one `openat` plus one `write` plus one `chmod` on a warm data
  root, plus one failed `openat`, one `mkdir`, and one `chmod` on the first write of an install.
  See the README's trust-surface record for the numbers and the method.

## [0.22.0]

### Added

- **clean:** `scan --quiet` omits `children_rollup` from stdout and shortens the closing note,
  keeping `status`, `target`, `snapshot`, the three coverage terms, `empty_directory_count`, both
  byte totals, `truncated_paths`, `errors`, `policy_sources` and `os_autoclean`. The snapshot file
  carries the rollup in full in both modes, so the flag drops a duplicate rather than data. Default
  output is unchanged: a caller already parsing the rollup off stdout keeps it. On a real
  `--max-depth 1` home-directory scan the payload fell from 7,247 to 893 bytes (88 %); on a
  200-child target, from 67,262 to 5,052 (93 %), because the rollup is the only part that grows
  with the frontier.
- **clean:** the Bash guard admits `--quiet` as a third valueless scan flag, at most one per
  invocation and with no trailing value, so the flag is reachable without widening the grammar. No
  pipe, redirect, or shell-operator allowance is added; that rejection is unchanged.
- **clean:** `--root-children` scans get their own quiet note, and report `empty_directory_count`
  on stdout like an ordinary scan does. Root-children mode's default note carries a coverage
  qualification nothing else on stdout encodes: the volume root and every skipped
  OS-owned/hidden/system/reparse entry were never walked, so the inventory is partial by
  construction and `children_rollup` covers the selected children only. The skipped entries are
  recorded as `root_children_skipped` in the snapshot alone and `truncated_paths` does not stand in
  for them, so quieting that sentence away would drop a fact rather than a duplicate. The quiet
  root-children note keeps the coverage sentence and drops only the rollup prose, and the field set
  `--quiet` documents now holds in both scan modes rather than in ordinary scans alone.

## [0.21.9]

### Changed

- `hygiene.py`'s home-match docstring writes its case-variant example with a `<user>` placeholder,
  and the tests that need a real home value compose it (`Path("/Users") / "alice"`,
  `Path("/home") / "missing"`) instead of spelling one literal. The values the tests compare are
  byte-identical to before, so every assertion proves what it did. The `clean` eval prompt and the
  launch-monitor transcript fixture take the same placeholder treatment. The org
  machine-specific-path detector reads a literal user-home or checkout path as a leaked machine
  path wherever it appears, including inside a test.

## [0.21.8]

### Changed

- **clean:** the frontmatter hook comments, the `--execute` sentence, the Dev Drive sentence, and
  the Gotchas opener state the current rule without issue numbers or a diff against an earlier
  wording. `reference/safety-model.md` states the Windows and macOS decline, the flagged-spelling
  set, the kill-switch delivery, the hook launch form, the guard failure detector, the
  `user_config` prohibition, the scratchpad rule, and the roll-up guarantee as present-tense rules
  with no issue numbers, plugin version pins, dates, or measured figures. One issue number is
  dropped from `reference/unsupported-platform-handoff.md`. Upstream `anthropics/claude-code` issue
  pointers stay.
- **setup:** two issue-number parentheticals removed; the guard's kill-switch scope now says
  managed settings are read first, then the user file, matching `lib/killswitch_config.py`.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.21.7]

### Added

- **Both PreToolUse rows carry a `statusMessage`.** The Stop row already had
  one, so a silent destructive-guard failure was legible while the guard itself
  ran unnamed: the spinner said nothing for up to 60 s on a Bash call that
  could be blocked. Now "Checking the disk-hygiene delete against its authorized
  roots..." on both the Bash and PowerShell rows. (#3719)
- **`hooks/hooks.json` carries a top-level `description`.** One line naming what
  this plugin's hook set does, on a field the hooks reference documents as
  optional and every hook set here omitted. (#3719)

## [0.21.6]

### Changed

- **`hook_telemetry.py` drops `telemetry_enabled()`, which had no caller.** The
  search was repo-wide rather than plugin-local: the only live spelling is the
  bash `hook::telemetry_enabled` elsewhere, the telemetry contract doc never
  names the Python function, no test touches it, and `emit()` already
  self-guards on an unset sink. The guard imports the module but never calls
  it. Nothing else in this group moved, because the remaining files are
  allow/deny and fail-closed surface that the sweep's safety boundary keeps out
  of scope. The pinned ruff wrapper is clean and the telemetry suite ran 3 of 3.

## [0.21.5]

### Changed

- **Test-harness tidyings from the repo-wide sweep.** The launcher's contract
  suite drops a fake-interpreter stub that was written and made executable but
  referenced nowhere, and folds its two remaining stub writes into the loop form
  the same file already uses; its engine-read contract block trades history
  narration for present-tense rationale, keeping both halves. The guard's
  `main()` loses a comment paragraph that narrated the comment's own two earlier
  revisions, with every mechanism fact it carried still stated in the paragraphs
  either side of it. One test flattens a dict lookup fed by a nested conditional
  key into a plain `if`/`elif`/`else`.
  No allow/deny list, scope check, dry-run gate, delete-safety predicate,
  symlink handling or kill-switch path was touched, and the cleanup engine and
  hook shim are not in the diff at all. The guard change is proven inert at the
  compiler level: identical AST and all 91 code objects equal across bytecode,
  constants, names and flags. The platform rewrite was checked over 211,111
  inputs with zero mismatches. Suites: 338, 3, 23 and 166 Python tests plus the
  three shell suites, all green.

## [0.21.4]

### Changed

- **The engine gate carries an `if` filter, `Bash(*hygiene.py*)`.** The gate only ever
  judges a command that carries the engine's file name (`_engine_gate_relevant`), so the
  filter is a superset of its own relevance check; every other Bash call no longer pays
  a Python interpreter start to be told it is irrelevant.
- **The engine gate is registered once per tool.** An `if` filter is scoped to the tool
  it names, so the single `Bash|PowerShell` entry carrying a `Bash(...)` filter never
  launched the gate for a PowerShell call. The `Bash` entry keeps the filter; a separate
  `PowerShell` entry carries none, because PowerShell filtering must match every
  subcommand of a compound command and would skip this kill-switch guard silently on a
  mixed line. Every PowerShell call therefore still pays the interpreter start, as it
  did before 0.21.4.

## [0.21.3]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.21.2]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.21.1]

### Changed

- **Manual-handoff docs name the hook-issued `ask`, not a guaranteed human prompt.** The
  PowerShell deletion lane returns `permissionDecision: "ask"`. Official PreToolUse docs say
  that value prompts the user to confirm and, since v2.1.211, forces the prompt even in auto
  mode, but an explicit `permissions.ask` rule is what those pages treat as forcing a prompt
  in `auto` and `bypassPermissions` (`dontAsk` auto-denies instead). The engine-apply step
  uses that same hook `ask`, so SKILL.md and README no longer call it a guaranteed final
  prompt. The safety model and unsupported-platform handoff now say so.

## [0.21.0]

### Changed

- **The guard's watchdog no longer blocks commands it never judged.** The
  internal deadline is wall-clock, so it measured contention as readily as it
  measured a stall, and this hook fires on every `Bash`/`PowerShell` call in
  every session. Under concurrent load an ordinary read-only command could
  cross the 10s deadline while the guard was still inside
  `_engine_gate_relevant`'s marker-free fallback, and the blanket `exit 2` then
  BLOCKED it, observed about six times in one session, each succeeding on an
  identical retry. At expiry the guard now distinguishes "could not decide"
  from "decided deny", and the downgrade is available in exactly one situation:
  **`engine-gate` mode with a provably marker-free command**, where the
  completed verdict would knowably have been the instant plugin-level defer, so
  `ask` is strictly more protective than the outcome the guard would have
  reached (a defer emits no decision at all and lets the command run) and
  strictly less blocking than the `exit 2` it replaces. Everything else keeps
  the pre-change deny: **`belt` mode always denies**, as do a command carrying
  the engine marker and a stall before the payload parses. Belt is the default
  the skill-frontmatter registration runs under, since it passes no `--mode` and
  `resolve_mode()` falls back to it, and there Bash is deny-by-default with
  `_engine_gate_relevant` never consulted, so a marker-free `rm -rf` would have
  been denied rather than deferred. Every path still delivers a decision,
  so the killed-hook fail-open ADR 0004 documents stays closed. Decision
  emission is now serialized and latched to one object,
  because two threads writing stdout would splice malformed JSON, which
  PreToolUse reads as no decision at all.

### Performance

- **The hook launcher resolves its interpreter once instead of on every tool
  call.** It re-derived the interpreter every invocation: a `sed` read of the
  engine for `MIN_PYTHON`, a whole extra Python spawned only to evaluate a
  version predicate, a `dirname`, and on the `py` branch a third spawn.
  Process creation is the dominant cost on Windows and the term that explodes
  under concurrent load. Measured spawn census for one warm invocation,
  counted through a `PATH` shim: **4 spawns to 1**. The remaining one is the
  guard itself. Interleaved A/B over 24 alternating pairs on a Windows host:
  p50 5446ms to 1418ms, p95 16991ms to 7874ms, median paired ratio 3.71x.
  Resolution logic is unchanged and still runs on a cache miss; the floor is
  now recovered inside the candidate interpreter, keeping `hygiene.MIN_PYTHON`
  the single origin. The resolved interpreter is cached under
  `$HOME/.cache/disk-hygiene`, keyed on the launcher's own (version-pinned)
  directory and invalidated by `PATH` change, loss of executability, a
  zero-length App Execution Alias stub, an interpreter newer than the record,
  or TTL expiry. Any miss or corrupt record re-resolves; a cache failure can
  never produce "no interpreter", which is the guard's silent fail-open.

## [0.20.35]

### Fixed

- **`lib/test_hook_telemetry.py` no longer races the fire-and-forget sink.**
  The sink's `>` redirect creates its output file empty before `cat` writes
  it, so the two sink tests' existence-polls could read an empty file on a
  fast host and fail on `json.loads("")` (about three runs in four on a fast
  Linux container). Both tests now wait for non-empty, parseable content with
  a five-second deadline, retrying on a truncated mid-write read as well,
  mirroring the `_wait_for_file` discipline the sibling suites already use.
  Production `hook_telemetry.py` is untouched; the suite is deterministic
  over repeated runs (12/12).

## [0.20.34]

### Changed

- **Behavior-preserving simplification sweep (batch-simplify).** The setup skill's
  `test_python3_alias_probe.py` replaces `make_file`'s hand-rolled `open(path, "wb")` context
  manager (with a dead zero-size guard) with the exact stdlib equivalent
  `path.write_bytes(b"\0" * size)`. Byte-identical file contents and permissions verified
  empirically for every size the suite uses; refutation-verified; 10/10 tests pass.

## [0.20.33]

### Changed

- **`setup`: normalized the probe-don't-recite directive and repaired residual grammar defects.**
  The directive had fractured under the same per-plugin de-slop campaign;
  `docs/PLUGIN-PHILOSOPHY.md` now owns the rule under a `runtime-grounded` clause, and the eighteen
  sites that campaign fractured carry one wording. Twenty setup skills assert the rule; the other
  two, `context-usage` and `rate-limits`, state it about their own scripts in their own words
  and are left for a separate pass, so the fleet is not yet down to a single form. Whole-repo
  extract-ssot sweep.

## [0.20.32]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/clean/reference/unsupported-platform-handoff.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.20.31]

### Fixed

- **`safety-model.md` named one valueless scan flag where the guard strips two.** The engine grammar
  section claimed `--confirmed-large-scan` was "the one valueless scan flag", while
  `destructive_guard.py` strips at most one each of `--confirmed-large-scan` and `--root-children`.
  The same document already documents `--root-children` in its root-children section, so it
  contradicted itself on a safety surface. The prose now matches the parser. Coupling pass, apply lane;
  no code change.

## [0.20.30]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.20.29]

### Changed

- **Behavior-preserving simplification sweep, wave 11 (batch-simplify).** hygiene.py:
  `reclaimable_local_bytes` uses the same walrus-filter `sum(...)` idiom `preview` already
  uses (callee pure, one evaluation per entry, empty input still int 0), and
  `entry_is_empty_directory` merges two branches with byte-identical bodies into one
  `isinstance(inventory, (dict, set))`; the repo's python-format hook reflowed two token-identical
  regions in the same file. test_python3_alias_probe.py moves a backslash-continued `with` to
  the parenthesized form. Adversarially refutation-verified; suites 317 + 10 green; guard,
  kill-switch, and destructive-boundary code untouched.

## [0.20.28]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** In the clean skill's engine,
  the Win32 magic literals in `windows_handle_state` became named module constants
  (`FILE_FLAG_BACKUP_SEMANTICS`, `FILE_ATTRIBUTE_NORMAL`, `OPEN_EXISTING`), keeping only the
  share-mode rationale as prose. No behavior change; test suite green before and after.

## [0.20.27]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.20.26]

### Changed

- **The README no longer pins a section of the clean skill's safety model by heading anchor.** The
  standalone-checkout handoff cited `skills/clean/reference/safety-model.md#standalone-git-checkout-evidence`;
  that anchor no longer exists, and the link now points at the file. Heading anchors stay private
  even for an intra-plugin cite, because renaming a heading is exactly the refactor the
  encapsulation contract protects (ADR 0018). Docs-hygiene sweep, L4-encapsulation.

## [0.20.25]

### Changed

- **`## Requirements and platform support` is a requirements section again.** It had grown to 81
  lines of design rationale and regression history under a heading that promises what you need in
  order to run this. Registration mechanics, the two guard surfaces, the kill-switch read, the Stop
  detector, the hook-lifetime caveat, and the Windows `python3` stub gotcha moved into a new
  `## How the guard is registered`. Six version deltas this file already carries were dropped rather
  than moved. Docs-hygiene sweep, L8-write-for-humans.
- **`## Plugin-acceptance security review` is now `## Security posture`.** The heading named the
  review that was conducted rather than the property a reader wants, and the section now opens by
  stating the posture. Every fact, measurement, date, and host detail survives. Docs-hygiene sweep,
  L8-write-for-humans.
- **The generated options block sits under `## Configuration`.** It was under `## Sources`, which
  means citations in every other plugin README here. The generated table itself is unchanged; a
  `## Configuration` heading was added above it. Docs-hygiene sweep, L8-write-for-humans.

## [0.20.24]

### Changed

- **`clean` split against the progressive-disclosure audit.** The unsupported-platform handoff,
  reachable only when `--execute` is requested on Windows or macOS and a human has approved an
  exact path list, moved to `reference/unsupported-platform-handoff.md`. That condition is now
  the pointer's when-to-read clause, so the body carries the rule and the spoke carries the
  procedure. No content was dropped.

## [0.20.23]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Removed the dead
  `import shutil` from `skills/clean/scripts/destructive_guard.py` (ruff F401; only comment
  mentions remained) and corrected the stale comment above `_READONLY_SUPPORTING_BASH_HEADS`
  to the code's actual contract (bare names denied outright; absolute trusted-path heads
  only); retargeted the one `guard.shutil` mock in `test_hygiene.py` to the same module
  object; removed two provably unreachable fixtures from `lib/test_hook_telemetry.py`;
  hoisted three method-local `import os` statements in `test_guard_launch_monitor.py`.
  AST comparison confirms exactly these four semantic deltas plus formatting. Suites green
  (317 + 23 + 3 + 17); no guard predicate touched.

## [0.20.22]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The "denied outright, not merely
  prompted" construction in `clean/reference/safety-model.md` restated positively as
  "an outright deny with no prompt fallback", which also drops a dash pair.

## [0.20.21]

### Changed

- **Instruction-surface de-slop (#2891, disk-hygiene cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.20.20]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.20.19]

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

## [0.20.18]

### Changed

- **`clean`: both single-repository routes name the Skill tool (#3002).** "Use
  `/repo-hygiene:clean`" became "Invoke `/repo-hygiene:clean` via the Skill tool", and the
  worktree-checkout bullet's "hand off to `/source-control:worktree status`/`cleanup`" became
  "hand off by invoking … via the Skill tool" (that target is `disable-model-invocation: false`,
  so the invocation-reach invariant permits it). Wording only.
  The scope boundary is unchanged. Follows the invocation-mode rubric's cross-skill phrasing rule,
  now unconditional after the fleet sweep.

## [0.20.17]

### Fixed

- The `disk_hygiene_enabled` row in the README's options table used a curly
  apostrophe in "clean skill's". It was the only genuine punctuation residue
  found across the marketplace's 1214 tracked markdown files, so it is repaired
  rather than exempted.

## [0.20.16]

### Changed

- `destructive_guard.py` drops three docstrings that restated their
  function names (comment-only; full hygiene suite green).

## [0.20.15]

### Fixed

- **`test_hygiene.py` no longer lets a fixture's git identity land in the caller's
  repository ([#2840](https://github.com/melodic-software/claude-code-plugins/issues/2840)).**
  The module clears `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE`,
  `GIT_COMMON_DIR`, `GIT_PREFIX`, `GIT_OBJECT_DIRECTORY` and `GIT_CONFIG` from
  `os.environ` at import. `git -C <fixture>` is a readability guard, not an
  isolation guarantee: `-C` changes directory, while an exported **absolute**
  `GIT_DIR` overrides repository discovery, so `git config`'s default `--local`
  scope resolves to the caller's gitdir and the fixture identity is written
  there instead, leaving the fixture with no `.git` and silently re-authoring
  the caller's next commit. That is the incident behind #2827. `GIT_CONFIG` is
  a **second** leak path rather than another spelling of the first: it replaces
  the file the `git config` subcommand reads and writes, so an identity write
  follows it past `-C`, past a cleared `GIT_DIR`, and past the working
  directory. Test-only change; no shipped skill, hook or engine behavior is
  affected.

## [0.20.14]

### Added

- **A per-immediate-child roll-up in every scan payload (#2851).** The skill tells operators to open
  a large target with `--max-depth 1` and reason over its immediate children, but the engine emitted
  only a flat per-entry list plus target-level totals, so the view the workflow prescribes existed
  in no engine output, and the triage that surfaced this was run off a hand-built PowerShell table.
  `children_rollup` now carries one row per immediate child with `name`, `kind`, `walked`,
  `logical_bytes`, `reclaimable_local_bytes`, `size_qualifiers`, `entry_count`, `newest_mtime_ns`,
  and `unwalked_reasons`; the row is present for every child the run covered, whatever that child's
  coverage, so a gap is visible per child rather than only in `truncated_paths`. `scan-complete`
  echoes the block alongside the snapshot.
- **The roll-up's bytes carry the same qualifier channel every other byte surface here has (#2851).**
  `logical_bytes` is a LOGICAL total, so a cloud placeholder's remote size, a hard link's shared
  object, and a sparse file's unallocated extent all inflate it above what deleting the child would
  return. This is the block `SKILL.md` tells the operator to lead the report with. Each row
  therefore also carries `size_qualifiers` (the union observed in the subtree) and
  `reclaimable_local_bytes` (unqualified files only), mirroring `target_reclaimable_local_bytes`.
  Both follow the same walked/null discipline as the other aggregates. Found by an adversarial
  fresh-context verifier, which measured a walked row reporting `logical_bytes: 10000000` for a
  sparse child in a payload whose `target_reclaimable_local_bytes` was 0.
- **`unhinted_entries`, the third coverage term (#2851).** `scan-complete` already reported `entries`
  and `hinted_entries`; it now also reports `entries` minus `hinted_entries`, every inventoried
  entry no hint judged, so a run with 7 hinted entries out of 40,247 reads as 0.017 % hint coverage
  rather than as seven findings. It counts every INVENTORIED entry, not only fully walked ones, which
  is a deliberate narrowing of the request's "walked entries carrying no hint": counted that way the
  three terms partition the inventory exactly, so `entries` is always `hinted_entries` plus
  `unhinted_entries` and neither number needs a caveat to add up. `SKILL.md` §3 documents both the
  roll-up block and the rate.

### Disclosed deviation from the requested behavior

- **Under `--max-depth 1` a non-empty child's totals are `null`, not numbers, and this is deliberate
  (#2851).** The request asked for a recursive byte total, entry count, and newest mtime per
  immediate child, populated under `--max-depth 1`. Those two constraints cannot both hold: a
  recursive total for a non-empty child is only knowable by walking that child, and walking it is
  precisely what the depth bound exists to prevent. Measured on a 740-path fixture, the bounded pass
  opens 8 directories, stats 41 paths, and inventories 8 entries with the roll-up, byte-identical
  to the same pass without it, while the unbounded walk costs 20 opens, 4,427 stats, and 740
  entries. The roll-up therefore reads only what the walk already recorded and reports the honest
  subset: exact numbers for loose files, empty children, and anything genuinely walked; `walked:
  false` with all three aggregates `null` and a named cause (`depth-cut`) for everything else. A
  partial subtree sum is never presented as a total and `null` never degrades to `0`, because `0`
  remains the genuine "this child is empty" answer that the zero-byte-residue work depends on.

## [0.20.13]

### Changed

- **Single, early-terminating read of the engine per hook launch (issue 2853).** The always-on
  `Bash|PowerShell` launcher used to run two separate full-file `sed` passes over the ~3,500-line
  engine, neither stopping at the match, to recover `MIN_PYTHON` from near the top of the file. It
  now runs one `sed` whose address-block `q` terminates the read at the `MIN_PYTHON` line.
  `hygiene.MIN_PYTHON` remains the floor's single origin (PR 1028), and `test_hygiene.py`'s
  `VersionFloorTests` shape/count lock still passes; `hooks/run-python-hook.test.sh` now asserts
  behaviorally (via a recording `sed` shim plus an argv replay against a two-floor fixture) that a
  launch reads the engine exactly once and that the read stops at the first match instead of
  scanning to EOF.
- **README states the hook's measured always-on share (issue 2853).** The trust-surface record's
  launch-count sentence is replaced with a measured figure per the hook-budget convention's method
  (2026-08-16, Windows 11 + Git Bash): ≈ 190–300 ms per shell tool call for the engine-gate hook
  across batches (92 single runs), ≈ 320–410 ms parallel wall for the two-registration set measured
  concurrently (`&` + `wait`, 60 pairs), of which the engine read accounts for ≈ 24 ms (≈ 13%) in
  the single-read form, down from ≈ 38 ms (≈ 19%) in the two-pass form. `hooks.json`'s
  `"timeout": 60` is unchanged.

## [0.20.12]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.20.11]

### Fixed

- **Flag the ordinary send-an-item-to-the-Recycle-Bin spelling (#2850).** The `Shell.Application`
  rule shipped for #2595 required the literal bin folder id, `NameSpace(10)` / `NameSpace(0xa)`,
  so `$sh.NameSpace('<parent folder>').ParseName('victim').InvokeVerb('delete')`, which addresses
  the item through its parent folder and never names the bin, returned no verdict and raised no
  prompt. That shape is now keyed on the delete VERB rather than on the folder id, and returns
  `ask` (or `deny` in audit-only mode) like every other recognized deletion spelling. The suffixed
  `InvokeVerbEx` spelling is covered by the same token, which a word boundary closed after
  `InvokeVerb` had excluded.
- **What the rule deliberately still does not catch (#2850).** `MoveHere` into an ordinary
  (non-bin) folder is a MOVE, not a deletion, and keeps deferring; so do `CopyHere` into an
  ordinary folder, non-delete verbs such as `InvokeVerb('open')`, the omitted default verb, and an
  opaque verb argument (`InvokeVerb($verb)`). The delete-verb set is enumerated, not
  identity-checked, and the pattern set now says so. A COM shell verb is named by the item's own
  verb collection, so completeness is not implied. The test note claiming `Move-Item` is the catch-all for these COM spellings is
  corrected: `_POWERSHELL_MUTATION_WORDS` matches neither `MoveHere` nor `InvokeVerb`.

## [0.20.10]

### Fixed

- **Restore the last two files #2635 never got back (#2590).** #2635 changed seven files; the
  stale-base squash in #2639 deleted them, #2714 restored four and #2803 restored four, and the
  overlap left `README.md` and `skills/clean/evals/evals.json` unrestored on `main`, a partial
  recovery the silent-revert canary cannot detect, because the deleting commit is already a
  recorded incident. The README's overview, approval-contract bullet, and deletion-report
  paragraph lead with tidiness again, and eval 12
  (`empty-directories-remain-first-class-tidiness-findings`) is back alongside eval 1's
  provenance-first expectation.
- **Three of the restored surfaces are corrected rather than restored verbatim (#2590).** Eval 1's
  expectation is byte-identical to #2635; the other three are not, and each deviation is
  deliberate. (a) The README approval bullet: #2635's own hunk was malformed and would have
  re-introduced a duplicated, truncated bullet; the replacement follows `SKILL.md` §5, which is the
  authority on what the approval table names. (b) The README deletion-report paragraph keeps the
  locked / changed / protected / needs-elevation / unverified enumeration that #2635's wording
  would have collapsed to "skips". (c) Eval 12's prompt is retargeted through the documented
  `--root-children` selection: as #2635 wrote it the prompt scanned `C:\` directly, which the
  engine has always refused, so the eval's expected output was reachable only by bypassing the
  confirmation gate.

## [0.20.9]

### Fixed

- **Re-land the engine half of tidiness-first reporting (#2590).** #2635 shipped
  `empty_directory_count`, plan `provenance`/`risk` validation, and preview/apply
  tidiness fields; a later stale-base squash deleted the engine while #2714 restored
  only the skill prose. Snapshot, `validate_plan`, `preview`, and `apply` again keep
  zero-byte directories first-class and require provenance/risk on every candidate.

## [0.20.8]

### Fixed

- **Windows read-only Bash allowlist was inert: 0 commands accepted (#2774).** Two
  compounding defects: (A1) MSYS path reinterpretation ran *after* `Path.is_absolute()`,
  which is False for POSIX-style heads on Windows-native Python, so `/usr/bin/ls` never
  reached the Git-root mapping; (A2) `_readonly_supporting_basename` did not strip
  `.exe`/`.EXE`, so real Git-for-Windows binaries never matched the allowlist. Move the
  MSYS branch ahead of the absolute gate and strip Windows executable extensions.
- **Engine-gate hard-`allow` leak for allowlisted inspection commands (#2774).** In
  `--mode engine-gate`, an allowlisted command that also names the engine path emitted
  `permissionDecision: "allow"`, bypassing the user's prompt in every consumer session.
  Downgrade that path to `ask`; belt mode still hard-allows.
- **Exclude user-writable `%LOCALAPPDATA%\\Programs\\Git` from NT trust roots (#2774)**
  and reword the trust-root comments so they no longer claim independence from
  environment-derived input.

### Changed

- **CI:** add a focused `disk-hygiene-guard-windows` lane (`windows-2025`, GuardTests
  only) so NT trust/MSYS/basename branches cannot regress silently on Linux-only CI.

## [0.20.7]

### Fixed

- **Re-landed the belt's read-only allowlist and session-honest docstring, and anchored
  its trust check (#2618, #2691).** PR #2641 merged from a tree predating PR #2639 and its
  squash merge reverted #2639 wholesale; CI stayed green because the revert removed the
  tests with the code. `resolve_mode()` again documents that a skill-frontmatter
  `PreToolUse` hook stays armed for the rest of the session rather than only while cleanup
  is the active work, and the read-only supporting Bash allowlist (`ls`, `test`, `stat`,
  `du`, `pwd`, `basename`, `dirname`, `find`, `file`, `[`) is restored as absolute paths
  under trusted system directories. `find` is gated by the full GNU/BSD side-effect primary
  set, everything else still deny-by-default.
- **Recycle Bin deletion spellings are recognized on the PowerShell belt (#2595).**
  `Microsoft.VisualBasic.FileIO.FileSystem::DeleteFile`/`DeleteDirectory` and
  `Shell.Application` `NameSpace(10)`/`NameSpace(0xa)` with `MoveHere`/`InvokeVerb` now
  prompt like `Remove-Item`. The skill's own manual-handoff lane recommends Recycle Bin
  removal, so these were the one deletion route the belt never saw.

### Security

- **Trusted-binary matching is anchored to a resolved installation root, not a path
  substring (#2618).** `_TRUSTED_READONLY_BIN_SUBSTRINGS_NT` matched fragments such as
  `/git/usr/bin/` and `/windows/system32/` anywhere in a path, so a repository-controlled
  `D:/anyrepo/git/usr/bin/find` was trusted and a planted binary carrying an allowlisted
  basename was hard-`allow`ed, bypassing even the user's own permission prompt. Trust now
  derives from independently located Git installation roots (`ProgramFiles`,
  `ProgramFiles(x86)`, `LocalAppData\\Programs`) and from `%SystemRoot%`, compared as an
  anchored case-insensitive path prefix, never from a `PATH`-selected `git.exe`.
- **`[` must clear the same executable-identity check as every other head (#2618).** The
  `[ ... ]` branch returned before the trusted-binary check, so `[` was trusted on name
  alone, the shell-function-shadowing exposure the guard itself cites to deny bare
  `python`/`python3`. It is now allowed only as an absolute trusted `/usr/bin/[ ... ]`
  form.
- **Bare allowlisted heads are denied (#2618).** `shutil.which("ls")` finds the system
  binary while Bash still executes an exported `BASH_FUNC_ls%%` first; only absolute
  paths under trusted system directories (MSYS `/usr/bin/...` mapped through the known
  Git root on Windows) can hard-`allow`.

## [0.20.6]

### Fixed

- **Re-landed tidiness-first reporting and corrected the belt's documented posture (#2590,
  #2618).** PR #2639 and then #2641 squash-merged from stale bases and silently reverted the
  prior markdown fixes (#2691). Reports are again ordered by tier and evidence strength, never
  by byte size, with empty directories as first-class findings; `provenance` and `risk` return
  to the plan schema; preview and apply lead with tidiness. The skill and safety-model docs now
  state that skill-frontmatter `PreToolUse` hooks stay armed for the rest of the session, drop
  the false exec-form claim (shell form since 0.17.9 / #2568), name the long-path Recycle Bin
  hard-stop, declare relocation out of scope, and thin Gotchas harness duplication into
  `safety-model.md` pointers. Guard-code recovery remains in the sibling lane.

## [0.20.5]

### Fixed

- **PowerShell `>>` append redirection is flagged like `>` (#2675).** `_POWERSHELL_OUTPUT_REDIRECT`
  matched neither character of a `>>` pair, because `(?![=>&])` rejects the first `>` and the
  lookbehind rejects the second, so `<cmd> >> append.txt` wrote a file with no prompt while the same command
  with `>` prompted. Append is matched explicitly (`>>`, `2>>`, `*>>`) without widening that
  lookahead, which the stream-merge exclusion from #2627 and the `$null`-discard
  exclusion from #2671 both depend on. `>> $null` stays silent, a discard rather than a file write, and requires a
  real token terminator after `$null` so punctuation continuations like `>>$null/out.txt` stay
  flagged.

## [0.20.4]

### Fixed

- **PowerShell `$null` discards (`2>$null`, `*>$null`, `>$null`) are no longer flagged as
  file-overwriting redirection (#2615).** The stream-merge exclusion released in 0.17.11
  closed only the `>&` form; the character after `>` in a discard is `$`, so every
  `2>$null`, PowerShell's `/dev/null` and the standard way to silence a noisy read-only
  command, kept prompting. `_POWERSHELL_OUTPUT_REDIRECT` now also excludes a `>` whose
  target is `$null`, spelled as guardrails' `ps::write_bypass` spells the same exclusion
  and matched case-insensitively (PowerShell variable names are). Only horizontal
  whitespace is skipped between `>` and `$null`, and `$null` itself must be followed by a
  real token terminator (whitespace, `;`, `|`, `)`, `}`, or end-of-string), so punctuation
  continuations like `>$null/out.txt` or `2>$null\evil.ps1` stay flagged as file writes.
  Real redirection still prompts: `2>out.txt`, `> out.txt`, `1>file`, `'data' > file`, a
  non-`$null` variable target (`2>$nullish`), and a command that discards one stream while
  redirecting another (`... 2>$null > out.txt`).

## [0.20.3]

### Fixed

- **The documented argument surface names the root-children flags again (#2588).** Resolving the
  conflict in #2641 inserted a fresh "Arguments and boundaries" opening paragraph above the existing
  one instead of merging into it, orphaning that paragraph's continuation. The section was left with
  two overlapping sentences, and the authoritative first one silently dropped `--root-children` and
  `--root-child <name>`, reintroducing exactly the wrong-argument-surface defect #2589 was filed
  for, against the feature #2636 had just shipped. The two sentences are merged back into one
  carrying every flag, and the skill's `argument-hint` now lists the root-children flags it had
  never carried. Documentation only: the engine has accepted both flags since #2636 and its
  behavior is unchanged.

## [0.20.1]

### Fixed

- **Empty directories at `--max-depth` are inventoried as size 0 (#2618).** A depth cut used to
  mark every boundary directory truncated even when it had no children. One first-child probe
  (no recursion, fail-closed on unreadable) now records empty boundaries as walked with size 0
  and keeps them out of the truncated set; directories with children and unreadable directories keep
  the previous not-walked marking. VCS and protection cuts are unchanged. Emptiness does not
  answer those refusals.

## [0.20.0]

### Added

- **A strictly evidence-gated manual path for provably redundant standalone Git checkouts
  (#2596).** `handoff-verify` accepts an optional `--vcs-evidence` file and remains read-only.
  Without that option, and in preview/apply unconditionally, VCS metadata and tracked content stay
  categorically protected. With it, the verifier relaxes only the Git-specific blockers and `.git`
  scan boundary after all four gates pass live: porcelain status is empty (including untracked,
  gitignored-but-present, and submodule dirtiness via `--ignored=matching`); every local branch tip
  plus a detached `HEAD` is confirmed by exact SHA through `gh api` against the checkout's
  configured `github.com` remote; every stash SHA appears in an independent declared checkout's
  stash list (or there are no stashes); and the checkout is bound to the existing exact-path
  operator-approval file. The live `.git` repository set must exactly match the evidence map, every
  common Git directory must remain inside the approved checkout (rejecting linked worktrees), and
  stash copies must sit outside every approved deletion path with a `--git-common-dir` distinct from
  the candidate's Git store (so a linked worktree of the same repository cannot count as a backup).
  Any missing tool, unsupported provider, dirty tree, unconfirmed head, unmatched stash,
  malformed output, timeout, or set/boundary mismatch retains the categorical reasons and returns
  `contested`; every non-Git protection remains untouched. The Bash guard admits only the exact
  read-only `--vcs-evidence <file>` handoff shape.

## [0.19.1]

### Fixed

- **Read-only supporting Bash allowlist verifies executable identity (#2591).** Bare
  names (`ls`, `find`, …) are allowed only when `shutil.which` resolves into a trusted
  system directory (`/bin`, `/usr/bin`, and siblings; Windows System32 / Git usr\bin
  when applicable). Absolute paths under those directories are allowed; relative
  path-qualified forms and PATH-shadowed binaries outside trusted prefixes fail closed
  (same rationale as denying bare `python`/`python3`). Symlinks are realpath'd so a
  trusted-prefix link into an untrusted tree is denied.

## [0.19.0]

### Fixed

- **Empty-directory counting is linear in inventory size (#2590).** Snapshot finalization
  precomputes parent paths once instead of scanning the full inventory per directory, so the
  tidiness metric stays tractable near the 250,000-entry limit.
- **Scan-error directories are not counted as empty (#2590).** When `os.scandir` fails, the
  directory is recorded as not-walked (unknown) and excluded from `empty_directory_count`, so a
  coverage gap is not reported as empty residue.

### Changed

- **Reporting is tidiness-first; reclaimable bytes are secondary (#2590).** Skill guidance,
  scan/preview/apply report fields, and the approval table now lead with provenance, what an
  entry is, why it is removable, and risk. Empty directories stay first-class and rankable via
  snapshot `empty_directory_count`, preview `empty_directory` / `empty_directories`, and apply
  `paths_removed` / `empty_directories_removed`. Byte totals remain available but no longer
  frame the run. Plan candidates require `provenance` and `risk` alongside the existing
  evidence fields.

## [0.18.0]

### Added

- **Root-children mode for OS-managed volume roots (#2588).** Targeting `C:\` or `/` without a new
  flag still fails closed, and nothing walks an OS-managed root as a whole. With `--root-children` the
  engine enumerates that root's immediate entries only, hard-excludes OS-owned / hidden / system /
  reparse / mount / protected-shell-folder / non-directory names (preferring more exclusions when
  ambiguous), and returns `root-children-selection-required` until the operator names one or more
  admitted directories via repeatable `--root-child <name>`. Selected children are audited into one
  snapshot and one report; the volume root's own files and every skipped entry are never inventoried.
  Documented in `skills/clean/SKILL.md` Arguments, the confirmation gate, the scan template, and
  `reference/safety-model.md`. The skill-scoped guard accepts the new scan flags.

### Fixed

- **Linux OS-provisioned root directories are excluded from root-children admission (#2588).** The
  Linux allowlist now matches the Windows/macOS posture for conventional OS roots (`home`, `root`,
  `tmp`, `opt`, `srv`, `media`, `mnt`, and the existing `bin`/`boot`/… set), so `/tmp` and `/home`
  are not reported as admitted audit targets.
- **Root-child selection preserves exact basenames on case-sensitive hosts (#2588).** On Linux,
  `--root-child Cache` resolves only to `Cache`, not a case-folded sibling such as `cache`, and the
  scan filter keeps that exact name. Windows and macOS remain case-insensitive.

## [0.17.11]

### Fixed

- **PowerShell stream merges (`2>&1`, `*>&1`) are no longer flagged as file-overwriting
  redirection (#2615).** `_POWERSHELL_OUTPUT_REDIRECT` matched the `>` inside `2>&1` because
  its lookaround only excluded adjacent `<`, `>`, and `=`. In PowerShell `>&` is only ever a
  stream merge and never designates a file, so ordinary diagnostic commands that capture
  combined output were prompting as mutations, approval-fatigue noise that blunts real
  deletion prompts, especially once the belt stays armed for the rest of the session (#2591).
  The detector now also excludes a following `&`; `2>out.txt` and `'data' > file` still
  prompt.

## [0.17.10]

### Fixed

- **Document the real clean-skill argument surface (#2589).** The Arguments
  section omitted `--max-depth` and `--confirmed-large-scan` (and related
  flags the engine accepts), which undercut the bounded-first large-target
  workflow the skill body requires.

## [0.17.9]

### Fixed

- **The skill-scoped guard launches in shell form too, closing the last exec-form instance
  (#2568).** `skills/clean/SKILL.md`'s frontmatter belt was the third and final registration left
  on exec form after #1416: `"command": "python3"` plus `args`, unchanged since #215 and so
  predating `hooks/run-python-hook.sh` entirely. Exec form is a bare `PATH` lookup, and on stock
  Windows `python3` resolves to the zero-length `WindowsApps\python3.exe` App Execution Alias
  stub, which is not a real executable: the belt could not launch there at all, and a failed hook
  launch is non-blocking, so it silently enforced nothing. Unlike the wired hooks this instance
  was **latent, not dead**. It works wherever `python3` is a real interpreter, so the
  conversion was held to argv equivalence rather than merely to launching: the vector
  `destructive_guard.py` receives is byte-identical before and after, verified against roots
  containing spaces and backslashes, with only argv[0] changing from the interpreter name to the
  launcher path. The command string substitutes **only** `${CLAUDE_PLUGIN_ROOT}`, the sole token
  Claude Code provides to a skill-frontmatter hook; `--authorized-data-root`
  `${CLAUDE_PLUGIN_DATA}` is deliberately **not** reintroduced, because that token is unavailable
  on this surface and causes launch refusal (#1014). Residual, unchanged: the launcher exits 0
  silently in guard mode when no interpreter resolves anywhere on its ladder, so this closes
  "cannot start against the alias stub", not "fails closed with no Python".
- **The skill-hook tests no longer encode the launch form they were meant to check.** Three tests
  in `skills/clean/scripts/test_hygiene.py` read the frontmatter form-specifically: one required
  an `args:` line (and would have raised on shell form), one hand-stripped quotes off the
  `command:` line, and one asserted the literal `python3` as the interpreter. That is the same
  bug-as-contract shape that let the wired guard ship dead twice. The frontmatter is now read into
  a hook mapping and fed to the existing form-agnostic `_hook_argv()` helper, so both surfaces are
  asserted through one path; the interpreter test now exercises `run-python-hook.sh`'s real
  resolution ladder instead of restating it. Two tests were added: one asserting the four
  portability properties for this surface (launcher named in `command`, no `args`, `shell: bash`,
  every placeholder double-quoted), verified to **fail** against the pre-change frontmatter, and
  one asserting the argv equivalence above.
- **Docs that described this hook's form are corrected.** `README.md`, `skills/setup/SKILL.md`,
  `skills/clean/reference/safety-model.md`, `hooks/run-python-hook.sh`'s header, and the
  `python3_alias_probe.py` docstring and operator message all stated that the belt launches as the
  literal `python3`, several of them as the rationale for a check. The reason is now grounded on
  the launcher rather than on a hook form that no longer exists.

### Changed

- **`/disk-hygiene:setup check` verdicts the interpreter LADDER, not `python3` alone.** Direct
  fallout of the conversion above: while the belt named `python3` in exec form, a stubbed first
  rung genuinely was a guard-launch failure, so step 2 mapped `store-alias-stub` straight to FAIL.
  Now that every surface routes through `hooks/run-python-hook.sh`, that mapping reports a healthy
  install as broken. A host with real Python installed without "Add to PATH" but with the `py`
  launcher has a stubbed `python3`, a working `py -3`, and a guard that launches on every call, yet
  would have been told to reinstall Python. Step 2 now treats the alias probe as **diagnostic
  input**, resolves the ladder in the launcher's own order (skipping stubs), and checks the
  selected interpreter against the parsed `MIN_PYTHON`. FAIL is unchanged in substance where it
  matters, an **exhausted** ladder or a below-floor interpreter both still FAIL under a disabled
  toggle, and a stubbed `python3` beside a working `python`/`py -3` becomes a **WARN** naming the
  real residual: a bare `python3` typed by hand still opens the Microsoft Store. The probe's own
  return values are unchanged; only the mapping to a verdict and the message wording moved.

## [0.17.8]

### Fixed

- **Wired hooks launch in shell form, restoring the destructive guard on Windows (#1416).**
  `0.17.6` moved both `hooks/hooks.json` registrations onto `"command": "bash"` + `args` to
  resolve a real Python 3 interpreter (#1504), and in doing so reintroduced the exact launch
  failure #1006 had already fixed for the skill-frontmatter hook. Exec form (`args` present) is
  a bare `PATH` lookup, and on Windows `bash` resolves to the WSL relay `System32\bash.exe`
  before Git Bash: `execvpe(/bin/bash) failed: No such file or directory`. A hook that fails to
  launch is a **non-blocking** error, so `destructive_guard.py` never ran and the PreToolUse
  gate silently enforced nothing on every such host. Both registrations now name
  `run-python-hook.sh` directly with `"shell": "bash"` and no `args`, which Claude Code routes
  through Git Bash instead of a `PATH` lookup. Every `${CLAUDE_PLUGIN_ROOT}` /
  `${CLAUDE_PLUGIN_DATA}` placeholder is double-quoted, so the argv is byte-identical to the
  exec-form vector across paths containing spaces. The #1504 Python-resolution behavior is
  unchanged. Only the launch mechanism moves. `hooks/run-python-hook.test.sh` previously
  asserted `.command == "bash"`, encoding the defect as the contract; it now asserts the
  portability property (launcher named in `command`, no `args`, `shell: bash`, every
  placeholder quoted).
- **Security records now assess the shell-form launch instead of asserting the old exec form.**
  The README trust-surface record and `skills/clean/reference/safety-model.md` still bounded the
  plugin-level hook by "exec form (no shell)", a safety claim the same change disproved, so the
  plugin's own security assessment reasoned from a false premise. Both now state what shell form
  does and does not guarantee: the command string is a fixed literal in the plugin's own
  `hooks.json` with no model-, repo-, or session-supplied interpolation, whose only substituted
  values are Claude Code's own double-quoted `${CLAUDE_PLUGIN_ROOT}`/`${CLAUDE_PLUGIN_DATA}`
  placeholders, verified byte-identical to the exec-form argv for roots containing spaces and
  backslashes, while noting that those placeholders are substituted textually before bash parses
  the result, so the quoting bounds whitespace and backslashes rather than every shell
  metacharacter. The invariant is now maintained by `hooks/run-python-hook.test.sh` and the
  form-agnostic `test_hygiene.py` hook helpers rather than being structural (repo-wide gate: #2569).
  `skills/clean/SKILL.md` split its single launch bullet per surface: the wired gate resolves
  Python through `run-python-hook.sh`, while the skill-scoped belt is the one still exec-form on a
  bare `python3` (#2568). `safety-model.md` dropped a stale claim that the `Stop` detector
  shares the guard's `python3` lookup and leaves that vector unreported, which #1504 already closed.

## [0.17.7]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.17.6]

### Fixed

- **Wired hooks launch through a bash Python resolver (#1504).** Both `hooks/hooks.json`
  registrations now invoke `hooks/run-python-hook.sh`, which resolves a real Python 3
  interpreter (rejecting the zero-length WindowsApps `python3` alias stub) before exec'ing
  the guard or the Stop detector. When no interpreter resolves, the guard still fails open
  (exit 0) and the detector emits a `systemMessage` on stdout, so the blind spot the
  detector exists to surface is visible even when bare `python3` cannot run.

## [0.17.5]

### Added

- **HOOK_TELEMETRY_SINK envelopes on both wired hooks (#1505).** The fleet's first
  native Python telemetry emitter (`lib/hook_telemetry.py`) mirrors
  `hook::emit_telemetry` for the stdlib-only `destructive_guard.py` PreToolUse guard
  and the `guard_launch_monitor.py` Stop detector. Meaningful outcomes emit
  `ok` / `blocked` / `error`; pure inapplicability short-circuits stay silent.

## [0.17.4]

### Fixed

- **Guard-launch detector scans transcript head plus tail (#1514).** Guard failures that fall
  outside the 2 MB tail window are no longer lost when a later turn appends a large record.

## [0.17.3]

### Fixed

- **PowerShell guard now surfaces move/rename/overwrite spellings (#387).** `Move-Item`, `Rename-Item`,
  `Set-Content`, `Out-File`, `New-Item -Force`, output redirection, and `Format-Volume`/`Clear-Disk`
  join the existing deletion-spelling `ask` bar on the PowerShell lane.

## [0.17.2]

### Fixed

- **`_discard_stream` no longer re-closes the fd it just repaired.** When stderr's fd was closed
  outright, `os.open(os.devnull)` could return that same fd number; `dup2` was then a no-op and the
  unconditional `close(null_fd)` left fd 2 closed again, defeating the null-device redirect. The
  guard now skips closing `null_fd` when it is the target fd. Covered by a unit test that closes fd
  2 before calling `_discard_stream`.

## [0.17.1]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `skills/clean/scripts/destructive_guard.py`: the quoted hooks-reference sentence on exit code
    1 being a non-blocking error, and `exit 2` being the policy-enforcement code, is still present
    verbatim.

## [0.17.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.16.0]

> Version note: `0.14.0` is never published. This entry claimed it while open, and 0.15.0 shipped
> first with a note pointing here; taking the next free number on merge is what keeps both entries
> truthful about the order they actually landed in.

### Fixed

- **Byte accounting can say "unknown" and "not reclaimable local bytes" (#1806).** Finding 2 of
  the live audit: a truncated subtree emitted `logical_size: 0`, byte-identical to a genuinely empty
  directory, while hard-linked names each contributed their full `st_size` to every total. PR #1818
  landed the `size_qualifiers` / `file_attributes` mechanism for cloud placeholders and deliberately
  left aggregates alone so this change could own the rest.

  Every entry now records `nlink` and `allocated_size` (cheap `st_blocks * 512` on POSIX; null on
  Windows where that field is absent). A truncated directory, whether by max-depth, protected name,
  or VCS boundary, carries `logical_size: null` and `not-walked` rather than pretending to be empty. Files
  with `st_nlink > 1` carry `hardlinked`; sparse files carry `sparse` when the platform exposes the
  signal. Snapshot, preview, apply, and the scan-complete summary each report
  `reclaimable_local_bytes` (or `target_reclaimable_local_bytes` /
  `reclaimable_local_bytes_removed`) as a figure distinct from the walked logical roll-up: every
  qualified entry is excluded, so a report can no longer honestly claim gigabytes removed when the
  observed free-space delta is ~0 because the bytes were shared, remote, or never inventoried.

### Follow-ups left open on #1806

Findings 3 (a `summarize` surface), 4 (Stop-detector marker amortization), 6 (probe path
provenance vs the guard's trusted settings channel), and 7 (run-state retention / snapshot path
containment) stay out of this PR. Each needs a design or coupled-grammar call rather than a
mechanical completion of the byte-qualification vertical slice. Findings 1 and 5 already shipped in
0.13.0.

## [0.15.0]

### Fixed

- **A confirmation question is unanswerable when its acceptance bar names something the question
  never showed.** The gate applied one bar, "an affirmative answer naming exactly the tier and path
  list just shown", to every question the skill asks, including the no-target prompt and §1's
  large-scan confirmation. Neither has presented a tier or a path list, so no reply a human could
  give satisfied the stated bar, and the two questions the gate exists to protect were the only ones
  it could actually be cleared for. The question surface rule and the answer floor (the user's own
  answer, this session, never inferred, stop on rejection) stay common to all four questions; what an
  answer must *name* is now stated per question: a directory for target selection, the target plus a
  deliberate unbounded walk for scan scope, the exact tier and path list for removal and the manual
  handoff. §1's and §6's cross-references now name their row instead of asserting the deletion bar
  applies unchanged, and the gate states the obligation that generated the defect: ask each question
  so it shows what its row requires the answer to name.

- **The confirmation gate fell back to an inline question only when `AskUserQuestion` was
  *absent*.** Permission mode `dontAsk` "auto-denies tools unless pre-approved … `AskUserQuestion` …
  denied even if you've allowed them"
  ([permissions](https://code.claude.com/docs/en/permissions), fetched 2026-08-08), which leaves the
  tool visible in the pool while every call fails; only a bare-name deny rule "removes the tool from
  Claude's context entirely". Absence and denial are therefore distinct states, and keying the
  fallback on absence let a `dontAsk` session pick a tool it cannot use and leave the destructive
  confirmation gate unsatisfied rather than asking inline. The fallback now triggers on absent,
  denied, **or otherwise unusable**, including a denial discovered only by calling it, so a state
  neither named case anticipates still routes to the inline question.

- **The `python3` alias probe could not be reached on a machine whose only alternate interpreter
  cannot run it.** `setup` step 1(b) classifies the `python3` resolution with a bundled inspect-only
  probe launched through some other interpreter, and routed to the PowerShell equivalent only when no
  such interpreter existed at all. A real-but-incompatible launcher is not absent, so the check had
  no path to a verdict and could classify neither the Store stub nor its own remediation.
  Python 3.6, which the same section already names as an interpreter that rejects
  `from __future__ import annotations`, and a legacy `python` 2.x are both such launchers. The PowerShell fallback now also
  covers a chosen interpreter that emits no verdict.

## [0.13.0]

> Version note: `0.11.0` is claimed by #1804 (PR #1818) and `0.12.0` by #1805 (PR #1819), both open
> against this manifest. This entry takes the next number so the three do not collide; merged in
> issue order the changelog reads contiguously.

### Fixed

- **Hint matching is case-insensitive, on every platform (#1806).** `has_protected_name()` casefolds
  and `matching_hints()` did not, so on Windows and macOS, where both spellings name the *same*
  file, protection was case-robust while discovery was not. Measured against the shipped baseline
  before the fix: `Thumbs.db`, `tmp-build`, and `scratch.md` each matched a hint while `thumbs.db`,
  `TMP-build`, and `Scratch.md` matched nothing.

  Every glob the engine evaluates now goes through one `glob_matches()` helper, covering hints,
  consumer protection globs, and the protection re-checks in the preview, verify, and apply lanes, so
  discovery and protection cannot disagree about what a name is. The protection-side globs move
  deliberately rather than by accident, and casefolding is the safe direction for both roles: a
  protection glob that matches more can only keep more, and a hint that matches more can only
  surface more for triage, since hints are discovery signals and never cleanup verdicts. The helper
  uses `fnmatchcase` on casefolded operands rather than `fnmatch`, whose folding follows the host
  platform. A matcher whose verdict changes with where the scan runs is not a matcher a protection
  can rest on.

- **Atomic-write staging remnants are hinted as a class, not as one producer's filename (#1806).**
  `*.tmp` requires `.tmp` as a *suffix* and `.claude.json.tmp.*` encodes one producer's exact
  prefix. Neither matches `.tmp` as an **infix** before a pid and random suffix, the standard
  write-temp-then-rename shape, while the producer-specific hint's own `reason` claimed to cover
  the class. A scan of one sibling plugin's state directory returned **`hinted_entries: 0` across 63
  entries**, 61 of which were remnants of exactly that shape; they surfaced only because a subagent
  read the directory positionally.

  A new `atomic-write-staging-remnant` hint (`*.tmp.*`, ceiling `medium`) covers the class.
  `.rate-limits.json.tmp.<pid>.<random>` and `settings.json.tmp.4` now hint where they previously
  matched nothing. The producer-specific hint still fires alongside it, since it carries a narrower
  reason and a class hint does not replace that.

- **The Bash denial text no longer under-reports the allow-list (#1806).** The documented bootstrap
  path is to submit a wrong shape so the denial teaches the grammar, and it enumerated four engine
  subcommands while omitting the read-only kill-switch probe that `_decide` allows before the
  classifier ever runs. A consumer learning the allow-list from the denial never learned the probe
  is permitted, and the probe is the step that lets the model state the kill-switch value honestly
  instead of assuming the default. The denial now also discloses the bundled engine's own path,
  which is the only route left when a rendered body's `${CLAUDE_PLUGIN_ROOT}` arrives unexpanded and
  the exact-path identity check denies every guess.

  The enumeration and the grammar are now one list: `classify_exact_engine_command` rejects any
  subcommand outside `_ALLOWED_ENGINE_SUBCOMMANDS` before its own dispatch, and both bundled script
  paths come from one accessor each, so the message cannot teach a grammar the classifier does not
  implement.

## [0.12.0]

> Version note: `0.11.0` is claimed by the cloud-placeholder fix (#1804, PR #1818), which is open
> against the same manifest. This entry takes the next number so the two do not collide; merge
> #1818 first and this changelog reads contiguously.

### Fixed

- **The engine gate's "provably a different file" escape no longer covers this plugin's own stale
  engines (#1805).** #1640 and #1611 fixed over-gating: a word naming an existing file that is not
  the bundled engine defers, so a consumer's own `tools/hygiene.py` is not mistaken for this engine.
  Claude Code keeps a replaced version's directory on disk after an update, so that same escape also
  covered every **previous version of this engine** sitting beside the current one, each a
  genuinely different file, each deletion-capable, and each answering to nothing but its own
  containment once the always-on gate defers.

  The consequence is a kill-switch bypass, not an unbounded-delete bypass: with
  `disk_hygiene_enabled: false` the plugin-level gate is the only guard whenever the clean skill is
  not the active work, and it deferred. The stale engine's own preview, approval-token, and platform
  blockers still applied. Versions at or below 0.8.1 predate settings-based kill-switch enforcement
  entirely.

  Measured on the audit host: 17 cached version directories, `0.3.0` through `0.10.2`, 16 carrying an
  intact engine (`0.9.4`'s is absent). Against the installed 0.10.2 guard, all 15 non-current engines
  resolve, are not `samefile` with the bundled one, and the plugin-level gate **deferred on an
  `apply --execute` invocation of every one of them**. The documented "about two weeks" retention
  bound does not hold in practice: `0.3.0` is still present, so the window is unbounded.

  The gate now refuses the escape to any path resolving inside
  `<plugins>/cache/<marketplace>/<name>`. That prefix is derived from the guard module's own
  `__file__`, not from argv or the environment, so nothing outside the process can redirect it, the
  same reasoning that keeps the kill-switch read off `CLAUDE_CONFIG_DIR`. A `--plugin-dir` checkout
  carries no such prefix and the narrowing is inert there, which is correct: a checkout has no cached
  siblings, and narrowing on it would gate a contributor's work on their own tree.

  **This does not relax or re-break #1640 and #1611.** A consumer's own engine-named script outside
  the cache still defers, on both the plain and the operator-carrying shapes; verified before and
  after against an identical synthetic cache layout, where the stale sibling flips from `defers` to
  `GATES` while the consumer tool stays `defers` and the bundled engine stays `GATES`.

  **Residual:** a *copied* engine, one carried outside the cache tree, is still outside the prefix,
  as it is outside every identity check the gate makes. That is the copy-evasion class the gate has
  always accepted, and the engine's own preview/approval-token containment remains the authority.

## [0.11.0]

### Fixed

- **Cloud-sync placeholders are now hard-protected instead of being the most attractive target in a
  home audit (#1804).** The engine's only structural defense against cloud-sync content was
  `is_linkish()`, which treats a Windows reparse point as protected. The dominant OneDrive
  dehydrated-placeholder class carries **no reparse bit when read through `os.lstat`**, so the whole
  subtree was walked and every placeholder was recorded as an ordinary file with
  `protected_reasons: []`. Its `logical_size` is the **remote** byte count while local occupancy is
  roughly zero, so the tree also looked like the largest reclaimable win on the volume. Deleting a
  placeholder propagates the delete to the provider, which for a tenant sync root is the
  organization's only copy.

  Measured on the audit host before the fix: 1,101 files walked, 872 dehydrated placeholders
  totaling 13,770,936,008 bytes, **0 of 872** flagged by `is_linkish()`. After the fix the same
  tree reports 842 entries carrying `cloud-placeholder` (the remaining 30 sit under subtrees an
  existing name protection already truncates), and the only entries left unprotected are the 229
  genuinely local, hydrated files.

  `hard_protection()` now contributes a `cloud-placeholder` reason from the file attributes it
  already reads, so the protection reaches every lane at once: `scan`, `preview`, `handoff-verify`,
  and `apply`'s pre-removal recheck all consult that one predicate. It is deliberately independent
  of the reparse test rather than folded into it: this is precisely the class a reparse test cannot
  see. Both flags are derived from a single `lstat` per ancestor, so the walk's stat load is
  unchanged.

  **`FILE_ATTRIBUTE_RECALL_ON_OPEN` is deliberately excluded from the predicate**, against the
  obvious reading of the attribute names. Its value, `0x00040000`, is the same number as
  `FILE_ATTRIBUTE_EA`, and Microsoft documents `RECALL_ON_OPEN` as appearing "only in directory
  enumeration classes" while every attribute read here comes from `lstat`
  ([File Attribute Constants](https://learn.microsoft.com/en-us/windows/win32/fileio/file-attribute-constants)).
  Read through `lstat` the bit therefore means "has extended attributes": a sweep of two non-cloud
  trees on the audit host found 1,552 fully-local files carrying it, including .NET build output and
  temporary `.node` files. Including it would have protected exactly the artifacts this engine
  exists to reclaim. With the bit excluded, the same 412,270-entry sweep flags **zero** false
  positives while the tenant sync root still flags correctly.

- **A tenant cloud-sync root is protected by name, not only by its contents (#1804).** Attribute
  protection covers placeholder *files*, but measurement showed the containing directories carry no
  cloud attribute at all, since 99 subdirectories under the tenant root all read plain `0x10`. A fully
  hydrated sync root therefore has no protected descendant, and deleting it still destroys the cloud
  copy. Name protection was exact-match and shipped the literal `OneDrive` only, so
  `OneDrive - <Organization>`, the documented shape of a OneDrive for Business sync root, whose
  tenant portion varies per installation, matched nothing.

  The baseline now carries a `protected_name_globs` list, matched casefolded through `fnmatchcase`
  so the verdict does not depend on the host platform's case rules. Consumers could not have closed
  this themselves: `protected_exact_names` is not overlay-extensible, and an overlay's
  `additional_protected_path_globs` are matched relative to the scan target, so a standing policy
  protects such a root only when the target happens to be its parent. Protection that must hold for
  every target has to ship in the baseline.

  The list is deliberately short, because a protected name applies at **every depth**: a protected
  directory is never traversed, and it reports `logical_size: 0`, which is byte-identical to a
  genuinely empty directory. Over-protection is therefore not free. It silently under-reports.
  Shipped: the glob `OneDrive - *` (measured on the audit host, and the documented shape of a
  OneDrive for Business sync root), the glob `Dropbox (*)` and the exact name `Dropbox` (Dropbox
  documents both `Dropbox (Personal)` and `Dropbox (<business name>)` as folder names), and the
  exact name `iCloud Drive`.

  Two candidates from the report were **rejected** after checking them. `Box` is a common enough
  directory name in source trees that protecting it at every depth would make ordinary directories
  untraversable and silently zero-sized. `Google Drive` is a legacy Backup-and-Sync name: current
  Google Drive for desktop streams to a virtual drive letter (`G:` by default on Windows,
  [Drive for desktop settings](https://support.google.com/drive/answer/13470231)), not to a folder
  under the user profile.

  Only the OneDrive class was measured. `iCloud Drive` and `Dropbox` were confirmed unprotected by
  name on the audit host, but their file attributes were never sampled, so they are protected on
  name alone and their placeholder behavior remains unverified. `iCloud Drive` carries the space
  and is the folder name Apple documents directly under the Windows user profile.

  Effect on the reported scenario: in a depth-1 scan of the user home, `OneDrive - <Organization>`
  moves from `protected_reasons: []` to `baseline-protected-name`, and the same path is now rejected
  outright as an audit target rather than silently scanned.

### Added

- **Per-entry `size_qualifiers` and `file_attributes` in the snapshot (#1804).** A recorded byte
  count carried no way to say "these are not local bytes", so a placeholder's remote size was
  indistinguishable from reclaimable content. Every entry now records the attribute word `lstat`
  already returned plus a `size_qualifiers` list, and a cloud placeholder is qualified whether or
  not it is protected. Protection stops the deletion, and the qualifier stops the misreading. This
  is an additive per-entry trace only; no aggregate's definition changes here.

### Changed

- **The clean skill's positional-triage rule reads an entry's own `protected_reasons`** rather than
  testing membership of `protected_exact_names`. Protection now also comes from name patterns and
  from live filesystem state, and a rule naming a single policy field walks straight past a sync
  root whose name embeds a tenant.

## [0.10.2]

### Fixed

- **The engine gate no longer denies commands naming a DIFFERENT file whose name ends in
  `hygiene.py` (#1611).** `_engine_gate_relevant` decided marker relevance with a bare substring
  test over the command string, so `test_hygiene.py`, this plugin's own test suite, read as an
  engine invocation. In any consumer session with the plugin enabled, that denied the natural
  commands for working on it: `python3 -m unittest -v .../test_hygiene.py` and
  `ruff check .../test_hygiene.py` were both refused, on the Bash tool and on PowerShell. The
  literal-parse path was already correct, since it basename-matched (`Path(word).name == _ENGINE_MARKER`)
  and deferred, so only the operator-carrying path misfired, which is why the failure looked
  arbitrary: the same command gated or deferred depending on whether it contained a `&&`.
  Relevance now uses that same basename equality everywhere, via one `_carries_marker` helper, so
  the two paths agree on what "is the engine" means.

  **This is a precision change, not a relaxation.** A basename test is only as good as the tokens
  it reads, so the narrowing is paid for by deriving those tokens as maximal runs of path-legal
  characters (`[^A-Za-z0-9._\-/\\:]+` as the delimiter). Enumerating shell syntax instead would be a
  losing game, because an assignment glues the filename with `=`, a list with `:`, and a
  metacharacter with `;`, and missing any one of them silently un-gates a real invocation. Inverting the question is
  total: `hygiene.py` is spelled entirely from the kept characters, so splitting on everything else
  can only expose the engine filename, never hide it. `engine=hygiene.py && python3 "$engine"
  apply`, `FOO=1 BAR=hygiene.py python3 "$BAR" apply`, `foo;hygiene.py`, `$(hygiene.py scan)`, and
  `true|hygiene.py` all still gate.

  Identity still outranks the filename for the newly-deferred name. Because `test_hygiene.py` no
  longer carries the marker, it routes to the marker-free branch, whose job is to catch a LINK to
  the engine under another name, and that branch scanned only whitespace tokens, so an operator
  glued to the path (`/tmp/test_hygiene.py;echo done`) left `...;echo` attached, `samefile` resolved
  nothing, and a link to the real engine deferred. The path-legal tokens are scanned there too now,
  which can only ever gate more. A link to the engine named like the suite gates beside `;`, `|`,
  and `&&`, and now also gates with no operator at all, where it deferred before this release.

  A relative marker path in an operator-carrying command is now treated as unknowable rather than
  provable. The "provably a DIFFERENT file" escape resolves a token against the **guard's** working
  directory, but that branch is reached precisely because the command carries an operator, and an
  operator can be a `cd`. From a directory holding an unrelated `hygiene.py`,
  `cd <plugin-scripts>;./hygiene.py scan` let the escape "prove" a different file and defer while
  the shell ran the bundled engine. The escape now requires an absolute path. This also closes two
  pre-existing fail-opens of the same shape (`cd <plugin-scripts> && ./hygiene.py apply` and its
  bare-name spelling), which deferred before this release. **Behavior change worth noting:** a
  consumer invoking its own `hygiene.py` by RELATIVE path inside an operator-carrying command
  (`python3 ./hygiene.py --help && echo ok`) now gates where it previously deferred. That is the
  fail-closed direction and it is deliberate. The guard cannot know which directory that path is
  relative to; an absolute path still defers.

  Two further shapes are handled where the token alone is not enough. A Bash line continuation is
  removed before tokenizing, because the shell eats `\` + newline while reading the line and
  otherwise it stays welded to the filename as `hygiene.py\`, hiding a multi-line invocation of the
  real engine. And the basename is taken by splitting on both separators rather than with
  `Path().name`, which is platform-flavored: `PureWindowsPath("/x/hygiene.py\")` yields
  `hygiene.py` while `PurePosixPath` keeps the backslash, so a `Path`-based predicate would gate on
  Windows and fail open on Linux.

  Copy-evasion coverage is untouched because it never routed through the marker: a link to the
  engine under any other name gates by `os.path.samefile` identity, and a byte copy remains the
  accepted residual the function's docstring already names.

- **The engine gate no longer denies a consumer's own `hygiene.py` because of how its parent
  directory is spelled (#1640).** Detection wants aggressive splitting and resolution wants whole
  paths, and one token list was serving both. The "provably a DIFFERENT file" escape requires an
  ABSOLUTE path, but it read the path-legal fragments, so any character outside that class split a
  consumer's absolute path and left the fragment carrying the filename relative, unprovable, and
  denied: `python3 /tmp/consumer+tools/hygiene.py --help && echo done` gated a file that has nothing
  to do with this plugin. `~` is what makes this ordinary rather than exotic. A Windows 8.3
  short-name segment (`C:\Users\<user>~1\...`) puts unpunctuated paths under ordinary temp
  directories into the same population. Resolution now reads the whole shell word containing the
  token, with quoted spans kept intact so a path with spaces resolves too, while detection keeps the
  fine tokens exactly as they were.

  The widening cannot travel: a token is paired with its enclosing word by SPAN, never by substring
  containment, so a marker token is only ever proved a different file by its OWN word.
  Containment-based pairing would let `python3 /abs/consumer/hygiene.py --help && python3
  hygiene.py apply` borrow the first word's absolute path to "prove" its bare second invocation
  different, and defer while the real engine ran. **Residual, deliberately left:** an operator with
  no surrounding whitespace (`python3 /tmp/c+x/hygiene.py&&echo done`) still gates, because the
  whole word is then `/tmp/c+x/hygiene.py&&echo`, which resolves to nothing. That is the fail-closed
  direction, and widening the tokenizer to chase it would re-open the gluing defect this release
  exists to close.

- **A filename spelling the FILESYSTEM resolves to the engine no longer bypasses the gate.** Win32
  discards trailing dots and spaces from a filename and resolves `::$DATA` to the main data stream,
  so `cd <plugin-scripts> && python hygiene.py. apply` opened and ran the kill-switched engine while
  no token's basename was the marker, so the guard deferred. 8.3 short names are a third spelling of
  the same kind. The fix asks the filesystem instead of listing spellings: a relative word is
  identity-checked against the ENGINE'S OWN directory, which is precisely the directory such a
  command must `cd` into for the alias to run. That closes trailing dots, trailing spaces, NTFS
  stream suffixes, and short names in one move, where enumerating them closes one per review round.
  The name predicate is unchanged and stays platform-independent; identity is what carries this.

  Verified as a differential against the pre-change guard over 89 command shapes: engine
  invocations, wrappers, assignments, concatenations, substitutions, pipes, backticks, redirects,
  line continuations, post-`cd` relative paths, linked aliases, filename aliases, punctuated and
  short-name consumer paths, proof-borrowing shapes, mentions, and near-miss names. Every shape
  holds its prior verdict except the intended ones: four filename-alias shapes and one path-list
  assignment move toward GATING, and fourteen consumer-path shapes move toward deferral. The suite
  gained four regression tests, including a mechanical check that the span-located token partition
  is identical to the split partition it mirrors, so a future refactor cannot quietly change what
  detection reads.

## [0.10.1]

### Documentation

- **Safety model now documents the live agent scratchpad hazard (#1637).** `machine-health`'s new
  `claude-temp-root` check routes its findings here, which makes a Claude Code temp root a named
  target for this skill. Its hazard is not the session running the clean but a *concurrently
  running other* session, whose scratchpad is an active working directory with no marker separating
  it from an abandoned one, and directory age cannot separate them, since a long-running session's
  scratchpad is old and live at once. The new "Live agent scratchpads" section records that no new
  machinery is needed: live-handle proof, live re-discovery of VCS markers, identity-and-descendant
  equality since snapshot, and immediate verdict expiry already hold the line structurally rather
  than by heuristic. It also states the two consequences plainly: a Windows temp root is a
  manual-lane job because the engine returns `execution-platform-unsupported` there, and a temp root
  is a low-confidence target however large it looks, because the tier follows what can be proven
  quiescent rather than what would be reclaimed. No behavior change.

## [0.10.0]

### Changed

- **`clean`'s approval points now state an invariant plus a conditional surface, instead of naming
  `AskUserQuestion` as the only way to confirm (#1724).** All three named that tool: the §1
  large-scan confirmation, the §5 removal approval, and the §6 unsupported-platform handoff. It is not always
  in the pool: permission mode `dontAsk` denies it unconditionally, a bare-name `permissions.deny`
  rule removes it from Claude's context entirely, and a `disallowed-tools` entry removes it from the
  pool while the skill is active, each leaving the text naming something absent. A new
  **Confirmation gate** section owns both halves once: the bar (the
  user's own affirmative answer, in this interactive session, naming exactly the tier and path list
  just shown; no prior general request, `--execute`, "clean everything", approval of another tier, or
  silence; never self-supplied or inferred; stop on rejection) and the surface (`AskUserQuestion`
  preferred because its answer cannot be fabricated, an inline numbered question when it is absent).
  The three sites now point at it rather than restating it. **The bar is unchanged**, and this
  plugin's model-independent floor is untouched. The skill-scoped hook still blocks ad-hoc deletion
  and still forces a final permission prompt for the exact engine `apply`, and the approval token
  still binds an apply to the previewed plan.

## [0.9.7]

### Fixed

- **A broken *stdout* turned the guard's deny into a fail-open (#1524), the seventh of the class
  #1449 closed and the one none of its in-process tests could see.** `_decide`'s decision `print`
  only buffers, so a closed stdout pipe raises nowhere inside `main`. The failure surfaces at
  interpreter shutdown, and CPython reports that by replacing the exit status with `120`. Measured on
  the merged code: a `deny` decision with stdout wired to a pipe whose reader is closed exited `120`,
  which PreToolUse treats as non-blocking, so the destructive command runs even though the guard
  decided to deny it. The module tail now flushes stdout itself, catching an undeliverable decision
  while there is still a decision to make. It denies at exit `2` with a diagnostic, because a
  decision the host never received is not a decision, then flushes stderr best-effort and
  `os._exit`s the resolved code, so a shutdown flush can no longer rewrite it. Reuses
  `_write_diagnostic`'s null-device fallback, extracted as `_discard_stream`. Covered by a
  real-subprocess `GuardTests` case against a genuinely closed stdout pipe (the in-process helpers
  never reach interpreter shutdown, so they cannot reproduce it).

  **Also closes #1526's independently-reported trigger (fd 2 closed outright, not merely broken) as a
  structural side effect**, without touching `_discard_stream` itself. #1526 exists because
  `_discard_stream`'s null-device repair can self-undo: when `os.open(os.devnull, ...)` happens to
  return the very fd being repaired (POSIX allocates the lowest free descriptor, so a *closed* fd 2
  is reused rather than a fresh one), `os.dup2` is a no-op and the following `close` re-closes it,
  and the pre-#1524 tail (`raise SystemExit(main())`) then hits that closed fd during the
  interpreter's own shutdown flush and gets rewritten to `120` the same way. Every exit path now ends
  in `os._exit` instead, which never runs that shutdown flush, so nothing downstream depends on
  `_discard_stream` having actually repaired the fd. The latent self-undo bug it describes is still
  present in `_discard_stream`, but can no longer surface as a rewritten exit code. Covered by a
  second real-subprocess case that closes fd 2 outright and forces the internal-error deny path;
  213 tests pass.

## [0.9.6]

### Fixed

- **The destructive-action guard could fail open on exit 1 with no diagnostic (#1423), distinct from
  #1242.** #1416's transcript sweep turned up one recorded occurrence: the plugin-level
  `hooks/hooks.json` `destructive_guard.py --mode engine-gate` hook launched successfully, ran for
  17054 ms, then exited `1` with empty stderr, on the post-#1242 command shape, not the
  `${user_config.*}` launch-refusal bug #1242 already fixed. Per the
  [hooks reference](https://code.claude.com/docs/en/hooks) (fetched 2026-07-25), PreToolUse treats
  exit `1` as non-blocking and proceeds with the tool call, and only exit `2` blocks, so the guard
  itself never issued a deny, ask, or allow: it simply stopped, and the destructive command ran
  ungated. The defect: only the top-of-`main` JSON-payload parse was wrapped in a `try`/`except`;
  every line of decision logic after it (now extracted into `_decide`) had no exception handling at
  all, so any bug or unexpected exception in that path fell through to Python's default
  unhandled-exception behavior: exit 1, silently. `main` now wraps the entire `_decide` call in a
  `try`/`except BaseException`, so any exception the guard's own code raises past the payload parse
  denies (exit `2`, one-line diagnostic on stderr naming the exception type and message) instead of
  falling open; exit `1` is no longer reachable from any internal path in the guard (`test_hygiene.py`
  `GuardTests` now injects a failure into `_decide` directly, into every function `_decide` calls in
  its real belt- and engine-gate-mode call graph, namely `resolve_mode`, `_engine_gate_relevant`,
  `resolve_disk_hygiene_enabled`, `resolve_authorized_data_root`, `is_exact_kill_switch_probe`,
  `classify_exact_engine_command`, and `powershell_decision`, and into a bare `KeyboardInterrupt`, asserting
  exit `2` with non-empty stderr and exit `1` never observed, in every case).

  **The 17-second duration investigated, not characterized (single unreproduced occurrence).** Every
  filesystem call already reachable from this module (`Path.resolve(strict=True)`,
  `os.path.samefile`, `Path.stat`/`read_text`) already caught `OSError` at its own call site, so a
  stall ending in `OSError` would not by itself explain an *uncaught* exception, narrowing the field
  without settling it. The strongest identified candidate for the stall itself, not for the exit-1
  bug: `_engine_gate_relevant`'s marker-free fallback calls `os.path.samefile` on every
  separator-containing word of *every* Bash/PowerShell command in *every* session (not only
  disk-hygiene commands) while resolving the plugin-level engine gate. An unreachable or slow-to-stat
  path referenced by an ordinary, unrelated command is a real, user-reachable way to block this hook
  for seconds. What argues against a plain uncaught exception as the full story: empty stderr is not
  what Python's default unhandled-exception handler produces (it writes a traceback), which leaves an
  external process kill (antivirus/EDR scanning `python3`, a transient OS resource issue) as an open,
  unconfirmed possibility this module cannot fix from inside the interpreter, since a truly externally
  killed process cannot run Python code to change its own exit behavior. What IS fixed regardless of
  which of these it turns out to have been: the guard now self-enforces an internal watchdog deadline
  (`DISK_HYGIENE_GUARD_WATCHDOG_SECONDS`, default 10s, comfortably above every legitimate
  invocation, which completes in milliseconds, and below the one observed 17054 ms occurrence) that
  denies (exit `2`, diagnostic on stderr) on a background timer if `_decide` has not returned by the
  deadline, instead of risking an unbounded hang toward the harness's own (600s-default) hook timeout.
  Both guard registrations (`hooks/hooks.json`'s plugin-level engine gate and `skills/clean/SKILL.md`'s
  skill-scoped belt) now also declare an explicit `timeout: 60` as a harness-level backstop, well
  below the previous implicit 600s default, in case the internal watchdog itself is ever prevented
  from running. 60 is the same proven value `guardrails` raised its own blocking PreToolUse guards to
  (`plugins/guardrails/CHANGELOG.md` `[0.15.1]`: 10-40x headroom over every real duration sample
  measured, well short of the 600s platform default), not the 20s this plugin started at.

- **Four residual fail-open paths in the new watchdog itself, all reported in review.** (1) Arming
  the watchdog sat *outside* the exit-2 boundary it protects: under OS thread or memory exhaustion
  `threading.Timer(...)` / `.start()` raises `RuntimeError: can't start new thread`, which reached
  the interpreter's default handler: exit `1`, non-blocking, destructive command proceeds. Failing
  to arm the guard's own deadline is exactly when the guard must deny, so construction and startup
  now run inside the protected boundary and fail closed at exit `2`. (2) `_watchdog_seconds`
  validated its `DISK_HYGIENE_GUARD_WATCHDOG_SECONDS` override with a bare `> 0` test, which `inf`
  (and `1e400`, which parses to `inf`) passes; `threading.Timer(inf, ...)` then accepts `start()`
  and dies *in the timer thread* with `OverflowError: timestamp out of range for platform time_t`,
  silently disarming the watchdog while the guard looks armed, and because it raises off the main
  thread, the exit-2 boundary never sees it. Non-finite overrides now fall back to the default like
  every other invalid value. (3) The watchdog was armed *after* `json.load(sys.stdin)`, so a stall
  in the stdin read itself ran with no deadline armed at all, so the declared hook `timeout` would
  fire first and the harness would cancel the hook with
  no `permissionDecision`, the exact non-blocking fail-open #1423 exists to close. One such stall is
  a Windows Win32-pipe late EOF, where the OS delivers the complete JSON payload but delays the EOF
  signal, the same class `guardrails` bounds in its bash hook fleet via `hook::buffer_stdin`,
  `plugins/guardrails/CHANGELOG.md` `[0.8.0]`. The watchdog now
  arms as the first action inside `main`'s fail-closed boundary, before the stdin read. (4) A valid
  but large override inverted the two deadline layers: the watchdog is the primary mechanism and the
  declared hook `timeout` is the backstop, which only holds while the watchdog fires *first*, so
  `DISK_HYGIENE_GUARD_WATCHDOG_SECONDS=600` meant the harness killed the process instead, and a
  killed PreToolUse hook yields no `permissionDecision`, so the command proceeds unguarded. Overrides
  are now clamped to `_WATCHDOG_MAX_SECONDS` (the declared 60s hook timeout less 10s of headroom the
  watchdog structurally cannot cover: interpreter startup before `main` runs, plus teardown after the
  timer fires). The guard cannot read its own hook `timeout`, because a PreToolUse payload does not
  carry it, so that value is duplicated in code and pinned to both registrations by
  `test_declared_hook_timeouts_match_the_watchdog_ceiling`, which fails the suite if either drifts.
  All four paths are covered by new `GuardTests` cases, including a real-subprocess test with stdin
  opened as a pipe that is never written to or closed (a stalled read on the host running the suite,
  not only a Windows Win32-pipe late EOF, reproducing the general "blocked in read" shape without
  needing that platform specifically); 209 tests pass.
- **A fifth fail-open path: the deny diagnostic could preempt the deny itself.** Both fail-closed
  exits write a one-line explanation to stderr first, and both wrote it with a bare `print`. If the
  hook host has closed or lost the stderr pipe, that `print` raises `BrokenPipeError` from inside the
  very handler about to deny. The exception escapes before `return 2` in `main` or `os._exit(2)` in
  `_watchdog_fire` runs, and the process exits with a status PreToolUse treats as non-blocking, so
  the destructive command proceeds ungated. On the timer thread it is worse: an exception there never
  reaches `main`'s exit-2 boundary at all. Both sites now route through `_write_diagnostic`, which
  makes the write best-effort and, on a failed write, points fd 2 at the null device so
  the interpreter's own shutdown flush of a still-buffered stderr cannot raise either (that failure
  exits 120, likewise non-blocking). The deny is carried by the exit code, and losing the message is
  acceptable where losing the deny is not. Covered by two new `GuardTests` cases, one per exit site; 211
  tests pass.
- **`GuardTests` no longer reads an operator's own watchdog override as the default.** The deadline
  is overridable by environment variable, and the guard's own timeout diagnostic tells operators to
  export it, so a value already exported in the shell running the suite leaked into every
  assertion about the DEFAULT deadline and failed it against a correct implementation. The class's
  `setUp` now strips that variable for the whole class; the cases that exercise an override still
  set it explicitly.

## [0.9.5]

### Fixed

- **A silent `destructive_guard.py` launch/runtime failure is now surfaced instead of looking
  identical to an approval (#1416).** A repo-operator investigation of the original #1416 report
  found both cited launch-refusal root causes already fixed and merged (#1242/0.9.0 here,
  repo-hygiene's own guard by #1006); what remained live was that "the guard denied nothing because
  it approved" and "the guard denied nothing because it never ran, or ran and died" were
  indistinguishable from outside the harness. A new detector,
  `skills/clean/scripts/guard_launch_monitor.py`, registers as a second, independent hook in
  `hooks/hooks.json`, on `Stop` rather than `PreToolUse`/`PostToolUse` to avoid repeating the per-tool-call
  cost class documented in
  `docs/adr/0004-rightsize-instruction-surfaces-by-incumbent-first-arbitration.md`'s D-12, and
  scans the session transcript's tail for `hook_non_blocking_error` records naming
  `destructive_guard.py`. On a match it emits one `systemMessage` per session (never a block, never a
  `permissionDecision`) naming the guard, the failure count, and the most recent failure's exit code,
  duration, and truncated stderr. It is a separate, stdlib-only process, deliberately not wired
  through the guard's own code, since a guard that cannot launch cannot report that it did not
  launch, and it fails silently closed on any read/parse error so it can never itself become the
  reason a turn is blocked. It covers only `destructive_guard.py`'s own command string: repo-hygiene's
  guard is out of scope (verified working separately), there is no retroactive scan of prior
  sessions, and, because both hooks are wired with the same literal `python3` command, the
  interpreter-resolution fail-open documented in the README (the WindowsApps alias stub, or a
  missing/broken `python3`) takes the detector down with the guard, so that one vector stays
  unreported until the detector gets a launcher independent of the guarded interpreter (#1504). The
  bounded tail read discards its first line only when the retained window actually starts mid-record:
  when `size - _MAX_TAIL_BYTES` lands exactly on a record's first byte, an unconditional discard threw
  away a whole record, which can be the session's only guard failure, silencing the very report the
  detector exists to make. The once-per-session marker is written only after the warning has actually
  left the process (`print` then `flush`, then mark): marking first meant a closed pipe or a kill
  between the two silenced every later `Stop` in the session while the broad never-fail-loudly handler
  exited quietly, reinstating the silence the detector exists to break.

## [0.9.4]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.9.3]

### Fixed

- **`setup check` now detects the Windows Store `python3` alias stub that fails the guard open
  (#1110).** The `clean` destructive-action guard hook launches the literal command `python3`. On
  stock Windows that name resolves to a zero-length `WindowsApps\python3.exe` App Execution Alias, a
  reparse stub that opens the Microsoft Store instead of running an interpreter, so the guard process
  never starts. A PreToolUse hook blocks a tool call only by emitting exit code 2 or a `deny` decision;
  a guard that never runs emits neither, so Claude Code lets the destructive Bash/PowerShell command
  proceed ungated. This recurs the 0.6.3 fail-open shape (hook launch failure treated as non-blocking)
  through a new vector: the guard's launch name resolving to the Store stub rather than a real
  interpreter. `setup check` now runs a bundled inspect-only probe
  (`skills/setup/scripts/python3_alias_probe.py`, covered by `test_python3_alias_probe.py`) that
  classifies the `python3` resolution, where zero length under a `WindowsApps` path component is the
  stub, without executing it, and orders the check so nothing (including the version-floor probe itself)
  executes the bare name `python3` until that verdict is `ok`: the probe is launched via an
  already-proven interpreter (`py -3`, `python`, or an absolute path), with a direct PowerShell
  inspection of the resolved path as the interpreter-less fallback. The check fails closed on every
  verdict except `ok`: the stub and an
  unreadable-identity (`indeterminate`) verdict both FAIL with remediation (disable the App execution
  alias, or put real Python ahead of WindowsApps on `PATH`), and an absent `python3` folds into the
  floor's missing-interpreter FAIL. The disabled-toggle FAIL→INFO downgrade is exempted for every
  step-1 failure: audit-only mode is enforced by the guard, both guard surfaces launch the
  literal name `python3`, and a guard that never runs can neither read nor enforce the configured
  `false`. So every non-`ok` verdict (`store-alias-stub`, `indeterminate`, `not-found`) stays fatal;
  so does a nominally `ok` resolution whose version probe then fails to launch at all, such as a corrupt
  or zero-length binary outside `WindowsApps`, a broken shim, or a permission error; and so does an
  interpreter that starts but reports a version below the floor, because launching the version probe
  proves only that something executes, not that it can run the guard's own source (Python 3.6, for
  example, rejects the guard's `from __future__ import annotations` and exits without a deny, which
  PreToolUse treats as non-blocking). The suite's test wrapper
  applies the same inspection to its own interpreter candidates before executing them. The README
  requirements section documents the vector.

## [0.9.2]

### Fixed

- **The anchored target root is validated by object identity, so benign directory churn no longer
  aborts an approved run (#384).** Preview and apply held the target root to full stat identity
  (`st_mtime_ns` and `st_size` included), but a directory's mtime and size flip whenever any direct
  child is added or removed. Human approval sits between scan and apply, so any unrelated write into
  a live target, commonly a home or an active project root, flipped the root's mtime and
  aborted the run with "anchored target changed since the snapshot," forcing a full rescan. Both
  sites now use the stable device/inode/type identity that directory candidates and `handoff-verify`
  already use; a replaced root still refuses. The check was never wrong-deleting, only over-refusing.

### Changed

- **`resolve_snapshot_target` no longer takes `strict_root_stat`.** With one root-identity standard
  across preview, apply, and `handoff-verify`, the parameter that selected between them is gone and
  the single refusal reads "target root was replaced since the snapshot."

## [0.9.1]

### Changed

- **The PowerShell lane's documented coverage now names what it does not flag (#386).**
  `reference/safety-model.md` and the clean skill's PowerShell gotcha described the lane as gating
  "known deletion spellings" without stating that destructive non-deletion spellings reach the tool
  with no guard verdict, audit-only mode included: `Move-Item`, `Rename-Item`, overwriting writers
  (`Set-Content`/`Out-File`/`>`/`New-Item -Force`), and `Format-Volume`/`Clear-Disk`. The
  gap is now disclosed where the security model is stated, naming the consumer's permission policy as
  its only backstop. The manual handoff's per-path approval covers the paths selected for removal, so
  it does not reach what these spellings collaterally destroy. Docs only; the guard's behavior is
  unchanged and closing the gap is tracked in #387.

## [0.9.0]

### Fixed

- **The `disk_hygiene_enabled` kill switch now enforces on both guard surfaces, closing the
  inert-by-default engine gate (#1019).** Through 0.8.3 the plugin-level engine gate (`hooks/hooks.json`)
  carried a bare `${user_config.disk_hygiene_enabled}` argument. Because the declared userConfig `default`
  is unimplemented upstream (#46477 / #39455 / #39827), an unset-but-defaulted token dropped the whole hook
  entry, so on a default install the gate never ran; the skill-frontmatter belt could not receive the value
  either (skill hooks get neither the `${user_config.*}` substitution nor `CLAUDE_PLUGIN_OPTION_*`). Audit-only
  mode therefore degraded from deny-outright to prompt-gated. Both surfaces now resolve the toggle by
  **reading it directly** from user-scope `pluginConfigs` in `settings.json`, so a configured `false` is
  denied outright on the Bash engine lane and the PowerShell deletion lane, whether or not the clean skill
  is active.

### Changed

- **Kill-switch delivery is a settings read, not a hook argument or environment variable.** The engine gate
  drops its `${user_config.*}` argument (fixing the hook-drop) and both surfaces call the new shared
  `lib/killswitch_config.py` reader. The user `settings.json` is located **solely** from the
  tamper-resistant `${CLAUDE_PLUGIN_ROOT}` both surfaces receive. The guard never falls back to
  `CLAUDE_CONFIG_DIR`/`HOME` for it, because those are environment values a repo `.claude/settings.json`
  `env` block can inject into hook subprocesses (carrying no provenance). A marker-less `--plugin-dir`
  checkout root leaves no trusted user path, so the user scope is skipped and the switch relies on managed
  settings, failing closed to enabled otherwise. Since Claude Code 2.1.207 `pluginConfigs` is honored only
  from user, managed, and `--settings` scope (project/local ignored), so a hostile repo cannot forge the
  value. Every absent, unreadable, or ambiguous read fails **closed to enabled**.
- **Managed (enterprise) settings are honored as the highest-precedence scope.** The reader also reads the
  platform managed-settings.json (`/Library/Application Support/ClaudeCode/` on macOS, `/etc/claude-code/`
  on Linux/WSL, `C:\Program Files\ClaudeCode\` on Windows, a fixed path, not `%ProgramFiles%`-derived, so a
  repo `env` block cannot redirect it); a value configured there overrides the user file, so an organization
  can enforce audit-only mode; the sibling `managed-settings.d/` drop-in directory is merged over it
  (later files win). The reader also matches only this install's exact `<name>@<marketplace>` key
  (derived from `${CLAUDE_PLUGIN_ROOT}`), so another marketplace's `disk-hygiene` entry cannot mask it. The
  one residual: a value supplied only through a session `--settings` file (a runtime CLI flag no hook can
  observe) is not enforced by the guard.
- **`kill_switch_probe.py` now delegates to the shared reader** (its behavior and single-line JSON output
  contract unchanged) so the report-only probe and the guard resolve the switch one way, not two.
- Docs corrected across `clean`/`setup` `SKILL.md`, `reference/safety-model.md`, and `README.md`: the
  "engine gate is inert until configured" and "audit-only reaches only the model, not the guard" caveats
  are removed; the guard is again the audit-only backstop.

### Design note

- This supersedes the planned SessionStart-hook + state-file delivery ("C′"). Both guard surfaces are the
  same script funneling through one resolve point, so there is nothing to distribute between sessions or
  surfaces: a direct read is a smaller trust surface (a settings *read*, no state-file *write*), honors a
  mid-session settings change, and needs no session-start timing dependency. Semantics are unchanged from
  the locked resolver decision: read user-scope `pluginConfigs`, ignore env, fail closed to enabled.

## [0.8.3]

### Fixed

- **RETRACTS 0.8.2's PowerShell claim, which was wrong (#1195).** 0.8.2 documented that "PreToolUse guards
  do not intercept PowerShell-tool commands" and scoped the PowerShell lane behind a preview caveat. A
  fresh-session controlled test falsified that: a `Bash|PowerShell` PreToolUse matcher **does** fire for the
  PowerShell tool on 2.1.218, the payload `tool_name` is literally `PowerShell`, and a live `Set-Content`
  through that tool was blocked. There is no harness firing divergence and no preview limitation involved.
  0.8.2's caveat overstated an un-isolated inference and is removed.
- **The real defect, now documented accurately: the plugin-level engine gate is inert whenever
  `disk_hygiene_enabled` is unconfigured.** `hooks/hooks.json` passes a bare
  `${user_config.disk_hygiene_enabled}`; upstream never implemented the declared userConfig `default`, so an
  unset-but-defaulted token is neither substituted nor exported as `CLAUDE_PLUGIN_OPTION_*` and its presence
  **drops the entire hook entry** (proven: token-carrying hooks vanish while token-free controls fire, and
  return once the key is configured). So the gate has never run for any consumer who never set the key, on
  Bash and PowerShell alike, which is the real shape of the reported "PowerShell bypass". The skill-scoped
  belt carries no such token and is unaffected. Every doc that claimed the gate "fires in every session"
  or that audit-only mode is "guard-enforced" corrected: the `clean` and `setup` `SKILL.md` files,
  `reference/safety-model.md`, and the consumer `README.md`. The code fix (a delivery channel that does
  not depend on the unimplemented `default`) is tracked separately.
  Recheck when the upstream gap closes (#46477 / #39455 / #39827).

## [0.8.2]

### Fixed

- **Docs no longer promise PowerShell-tool deletion protection that does not fire on current builds
  (inbox `173656`).** `skills/clean/SKILL.md` and `reference/safety-model.md` asserted the PowerShell
  guard belt "turns deletion spellings into a final human permission prompt" and that a configured
  `disk_hygiene_enabled=false` blocks the PowerShell lane. On Claude Code 2.1.218 (Windows, reproduced)
  a `Bash|PowerShell` PreToolUse hook fires for the Bash tool but does **not** intercept
  PowerShell-*tool* commands. The PowerShell tool is a documented *preview* feature
  ([tools-reference](https://code.claude.com/docs/en/tools-reference)) and PreToolUse interception of it
  is not a listed preview limitation, so the belt and the kill switch's reach into the manual PowerShell
  lane are inert there. The claims are now scoped as the guard's *intended* design with an explicit
  version-pinned preview caveat + recheck trigger; on Windows the protections that actually hold are the
  manual lane's per-path `handoff-verify` approval and the consumer's baseline permission policy.
  Observed effect only: the mechanism (matcher firing vs Windows payload delivery vs `tool_name`) is not
  yet isolated (recheck by adding a logging `PreToolUse` `matcher: "PowerShell"` hook in a fresh session
  and confirming it fires for a PowerShell-tool command); the upstream docs-vs-behavior divergence is
  held for a report once isolated.

## [0.8.1]

### Changed

- **`--execute` now gates every deletion lane, including the manual handoff (#1113, F7).** A
  deliberate semantic unification, not a restatement: the flag previously read as "offer the gated
  ENGINE lane", which can never apply on Windows/macOS, leaving the manual lane's gate ambiguous,
  and consumer sessions read it both ways (one proceeded to manual deletion without `--execute`).
  The clean skill now states the unified contract in one sentence at the argument definition and
  requires `--execute` in the manual-handoff precondition, for lane symmetry.

### Fixed

- **Doc corrections from the 0.6.4 consumer audit (#1113, F9/F10).** Safety-model trust boundaries
  now name standing-policy `additional_hints[].reason` prose as untrusted claims requiring
  independent evidence (additive-only design means hints cannot authorize, but the prose reached
  triage reasoning unlabeled). Setup SKILL.md and the README now say `preview` *reports
  `execution-platform-unsupported` as a per-candidate blocker* rather than "returns" it (it was
  never a top-level status), and the README states once that the Recycle-Bin / Trash naming is a
  model-layer distinction only. The engine treats Windows and macOS identically. F10(c)'s
  restructure-the-hub suggestion is DECLINED with evidence: the repo's `.markdownlint-cli2.jsonc`
  sets `"MD013": false` (no line-length rule, since the complaint came from an out-of-repo lint run) and
  the skill-quality gate passes the hub at its current length.

## [0.8.0]

### Added

- **`hygiene.py handoff-verify`: deterministic revalidation for the manual lane (#1109).** New
  read-only subcommand: takes the snapshot plus the human-approved exact path list
  (`{"version": 1, "paths": [...]}`, same containment rules as plan candidates) and reruns the
  engine's identity/reparse/protection/descendant/VCS/handle checks per path against live state,
  emitting one machine-readable verdict each, `clear` / `drifted` / `gone` / `contested`, and
  never deleting anything. Platform execution blockers deliberately do not apply (the subcommand
  exists exactly where apply is unsupported); every unverifiable condition fails closed into
  `contested`. Exit 0 all-clear, exit 3 otherwise. The target-root gate reuses preview's checks but
  tolerates the root directory's own metadata churn (stable device/inode/type identity instead of
  full stat identity, because deleting an approved root-level item changes the root's mtime, and the
  manual lane deletes one item at a time with a re-verify between items); a replaced root still
  refuses. The clean skill's manual-handoff lane now writes `handoff-paths.json`, runs
  handoff-verify immediately before deletion, and acts only on verdict-`clear` paths, bringing
  snapshot binding to Windows/macOS without adding an engine deletion lane (captures most of the
  declined F12 value; #1116's affirmation records this as the intended alternative). The Bash
  guard admits the exact `handoff-verify --snapshot <s> --paths <p> [--data-root <d>]` shape as a
  read-only invocation, including in audit-only mode (kill switch keeps blocking every deletion
  lane; verification is reporting). Safety model documents the verdict vocabulary and the
  emission-time-only validity of `clear`.

## [0.7.3]

### Added

- **Test coverage for the least-observable engine paths (#1114).** Test-only release, with no engine
  behavior change. The paths a consumer can least verify live now have direct tests with mocked OS
  surfaces, exercised identically on both CI lanes regardless of host platform:
  `windows_handle_state` CreateFileW error-code mapping (32/33 → open, 5/1314 → needs_elevation,
  unknown codes fail closed as unverified; handle closed on success; directory probes use
  backup semantics), `posix_handle_state` lsof parsing (missing lsof, diagnostics on stderr,
  unexpected exit codes, and timeouts all fail closed; directory vs file command shapes),
  `windows_storage_sense_state` registry reads (set/zero/missing values, missing key),
  `_decode_mountinfo_path` octal decoding (escapes, non-octal and truncated sequences left
  verbatim), and the non-Git VCS marker branch (nested, enclosing, and casefolded markers all
  flag `vcs-state-unverified`). No latent engine bugs surfaced while writing them.

## [0.7.2]

### Fixed

- **PowerShell lane narrows the engine deny from substring to invocation classification (#1112).**
  The lane denied ANY command containing the substring `hygiene.py`, blocking commands that
  merely NAME the script (live-observed, F6) while a renamed copy evaded it anyway. The engine
  check now uses the same invocation classifier as the plugin-level gate (bundled-file identity +
  launcher rules): bare-name and consumer-file mentions defer. Deliberately NOT deferred: a
  command whose argument IS the bundled engine, even under a read-verb spelling
  (`Get-Content <engine>`), because PowerShell aliases and profile functions shadow cmdlet names, so a
  verb name proves nothing about what executes (review finding); the deny message points at
  non-shell file tools for reading the engine source.

## [0.7.1]

### Fixed

- **PowerShell mutation guard covers instance-method `.Delete()`, and robocopy mirror/purge/move
  (#1111).** The .NET-delete pattern required `::` before `delete`, so `$item.Delete()` executed
  with no guard flag (live-observed in the 0.6.4 consumer audit, F4); it now also matches
  `.Delete(`. `robocopy` with `/MIR`, `/PURGE`, `/MOV`, or `/MOVE` (mass deletion via mirroring)
  now raises the final ask prompt and is denied in audit-only mode; plain `robocopy /E` copies
  stay untouched. The truncation family (`Set-Content`, `Out-File`, `New-Item -Force`) is
  DECLINED with reason: those spellings are ordinary file-writing work, and an ask-tier belt that
  fires on every write during a cleanup session trades too much friction for a raised bar the
  engine's own containment already backs. Design stays raised-bar-not-fail-closed.

## [0.7.0]

### Added

- **Split guard registration: the plugin-level engine gate delivers the kill switch and data-root
  authority (#1105, #1106, #1107).** The destructive guard now registers on two surfaces. A NEW
  plugin-level `hooks/hooks.json` PreToolUse hook runs `destructive_guard.py --mode engine-gate`
  with `${user_config.disk_hygiene_enabled}` and `${CLAUDE_PLUGIN_DATA}` substituted in exec form
  (both channels docs-verified), so a configured `false` (audit-only mode) is guard-enforced
  against engine invocations in every session, and `--data-root` authority no longer depends on
  reconstruction from the plugin root. In engine-gate mode the guard defers instantly with no
  output for any command that does not reference the engine, so unrelated work is never taxed. The
  skill-scoped belt (deny-by-default Bash + deletion-spelling PowerShell discipline) is unchanged
  and remains scoped to active cleanup. The gate acts on parsed engine INVOCATIONS, not mentions:
  `git diff -- hygiene.py`, `rg hygiene.py`, or `echo hygiene.py` defer, a word resolving to a
  DIFFERENT existing file named `hygiene.py` (a consumer's own tool) defers, and interpreter
  options before the script (`python3 -B`) cannot slip the gate; unparsable
  marker-carrying commands fail closed into the gate (review finding on the implementation PR). GuardTests now exercise the exact channel set the shipped
  plugin-level registration receives (`run_guard_engine_gate` grid), closing the
  tests-prove-undelivered-channels gap. Trust-surface delta recorded in the README's
  plugin-acceptance security review section. Docs record the observed-vs-documented hook-lifetime
  discrepancy (session-long belt firing, producer-reported, with #1105 tracking the interactive repro)
  and that PreToolUse hooks fire inside subagents. The maintainer's re-affirmation of the
  Windows-engine-execution decline (#1116) is recorded in the safety model with its reversal
  trigger.

## [0.6.5]

### Fixed

- **Manual-handoff lane: container-wide deletions now require immediate pre-execution
  re-enumeration (#1108).** An approval for a container-wide operation (`Clear-RecycleBin`,
  emptying the Trash) was bound to a prose item list that could go stale between approval and
  execution. Items landing in the container after approval would be destroyed under an approval
  that predated their existence (a live near-miss in the 0.6.4 consumer audit, F2). The clean
  skill's unsupported-platform handoff now forbids container-wide deletion commands outright,
  since review showed even immediate re-enumeration leaves an approval-to-execution window against a
  live container, and satisfies "empty the container" by per-item deletion under the lane's
  per-path revalidation, so unenumerated arrivals survive. Also documents that Recycle Bin / Trash reversibility is conditional: bin size caps,
  policy-disabled bins, or non-NTFS/network volumes can silently make removal permanent.
  `Clear-RecycleBin` added to the PowerShell guard's mutation words, and module-qualified
  deletion cmdlets (`Module\Remove-Item`, `Module\Clear-Content`, `Module\Clear-RecycleBin`) now
  match a companion pattern the word boundary's lookbehind previously rejected (review findings
  on the same PR; the guard word is defense-in-depth for attempted container ops, which the
  manual lane now forbids). The broader F4 spelling additions
  (`.Delete(`, robocopy purge flags) remain tracked in #1111. Engine-side changed-since-scan
  gotcha now cross-references the manual lane's re-enumeration rule (closes #1108's third
  acceptance criterion in both directions).

## [0.6.4]

### Fixed

- **A non-OS volume root (e.g. a Windows Dev Drive) is no longer blanket-rejected (#984).** A
  whole-volume root was refused purely structurally, on Windows by the mount-point gate (every drive
  letter is `os.path.ismount` True), backed by a `parent == root` filesystem-root check, with no
  reasoning about the volume's purpose, blocking a legitimate non-OS volume. Root classification is
  now reasoned: an OS-managed root (the OS drive holding an existing Windows install / `Program Files`
  / `ProgramData`, or `/` holding `/bin`, `/etc`, …) is still denied, while a non-OS volume root, a
  drive root carrying only the per-volume metadata every volume has (`System Volume Information`,
  `$Recycle.Bin`) and no OS-install marker, is now a valid target. The target-level mount rejection
  is scoped to non-root mount points, so nested and bind mounts stay hard-blocked; per-entry
  mount/OS-managed/VCS/identity protections and the preview + per-tier approval gate are unchanged.
  Scan and preview share one unverified → OS-managed → non-root-mount target-check ordering. A
  now-valid non-OS volume root composes with the large-target scan gate (0.5.0): it is a known-large
  root (`large_scan_reasons` reason `non-os-volume-root`), so an unbounded whole-volume walk returns
  `large-target-confirmation-required` unless bounded with `--max-depth` or confirmed with
  `--confirmed-large-scan`.

## [0.6.3]

### Fixed

- **The destructive-action guard was failing open on the bundled `clean` skill.** The
  skill-frontmatter PreToolUse hook passed `--authorized-data-root ${CLAUDE_PLUGIN_DATA}` in its
  args, but Claude Code refuses to launch a skill-scoped hook that references `${CLAUDE_PLUGIN_DATA}`
  (it is plugin-only; only `${CLAUDE_PLUGIN_ROOT}` is available to skill hooks) and treats the failed
  launch as a non-blocking error, so the guard silently never ran and `rm -rf`, engine `apply`, and
  the PowerShell deletion belt were all ungated. This recurs the fail-open shape earlier fixes
  addressed through a new vector (hook launch failure via an unsupported substitution token); the
  0.4.4 premise that "inline placeholder substitution resolves in exec-form hook args" does not hold
  for `${CLAUDE_PLUGIN_DATA}` in a skill-scoped hook.
  - The hook now passes only `--plugin-root ${CLAUDE_PLUGIN_ROOT}`, the sole substitution a skill
    hook receives, so it always launches. `destructive_guard.py` derives the authorized data root
    from the plugin root using Claude Code's documented persistent-data-directory layout
    (`<plugins>/data/<id>`, `<id>` = the sanitized `<name>@<marketplace>`). Every failure mode is
    fail-closed: an unrecognized layout yields no authority, so `--data-root` engine calls are denied
    while the destructive-action guard stays fully active. A direct `--authorized-data-root` and the
    `CLAUDE_PLUGIN_DATA` environment variable remain accepted as additional/fallback channels for
    hosts that can supply them.
  - **Known limitation (platform gap):** the `disk_hygiene_enabled` kill switch can no longer reach
    the guard on a skill-frontmatter hook. Its only channels are the `--disk-hygiene-enabled` argv
    flag (which needs the `${user_config.*}` substitution skill hooks do not receive) and the
    `CLAUDE_PLUGIN_OPTION_DISK_HYGIENE_ENABLED` environment variable (which the runtime does not
    inject into skill hooks). The guard therefore defaults to enabled and cannot honor a configured
    `false` by denying outright; it still forces a human prompt before every mutation, and the skill
    body's substituted value lets the model self-enforce audit-only. This never functioned on 0.4.6
    either (the hook did not launch at all), so it is a documented gap rather than a regression.
    Delivering the kill switch to a skill-scoped guard needs a channel skill hooks do not yet have.
    (#983)

## [0.6.2]

### Fixed

- **Windows platform posture no longer reads as if the engine deletes there.** `setup check`'s
  platform-posture step said "Windows (full, `lstat` reparse + Win32, never UAC)", but "full"
  described only the audit lane. `clean`'s preview returns `execution-platform-unsupported` on
  Windows and removal is a manual Recycle-Bin handoff. The posture line (and the README's Windows
  bullet) now keeps the lanes visibly separate: full **audit**; engine **execution unsupported**;
  manual, per-path Recycle-Bin handoff after explicit approval. macOS gains the matching manual
  Trash note.
- **"Skill-scoped guard" wording now says what the scope means.** The `destructive_guard.py`
  PreToolUse hook is registered in the `clean` skill's frontmatter and fires only within that
  skill's context; setup's own probes and any direct `hygiene.py` invocation rely on the engine's
  built-in containment, not the hook. One clause in `setup check` step 1 and the README
  requirements bullet now states this instead of implying always-on protection.
- **The security review's Configuration bullet no longer claims "no `userConfig`".** That claim
  has been stale since 0.3.0 introduced the `disk_hygiene_enabled` toggle; the bullet now
  describes the actual surface (one non-sensitive boolean that can only narrow the destructive
  surface) with the review conclusion unchanged.

## [0.6.1]

### Changed

- **The Python version floor now has one origin.** The "3.11+" floor was hand-maintained in at
  least five places: `hygiene.py`'s runtime check (the real enforcement), both `.test.sh`
  wrappers, both SKILL.md files, and the README. Meanwhile the setup skill told itself to "probe
  what they actually require, don't recite this file"; a future bump would drift the copies
  silently. The floor is now the module-level `MIN_PYTHON` constant in `hygiene.py`: the runtime
  check and its error message derive from it, a regression test locks the constant's greppable
  line shape and proves enforcement uses it, both test wrappers parse it instead of restating
  the number (failing loudly if the parse breaks), `setup check` step 1 derives the probed floor
  from the constant, and the remaining prose mentions are annotated as pointers or convenience
  copies of that origin.

## [0.6.0]

### Added

- **Deterministic kill-switch probe** (`skills/setup/scripts/kill_switch_probe.py`): a report-only,
  stdlib-only read of the configured `disk_hygiene_enabled` value from
  `pluginConfigs[<plugin-id>].options` in the user `settings.json` (`CLAUDE_CONFIG_DIR`-aware). It
  emits one JSON line with the `effective` boolean, its `source`
  (`configured` / `default` / `indeterminate`), a `degraded` flag, and the matched entries. The
  guard's Bash allowlist now permits exactly the argument-free bundled probe invocation (any
  argument, bare `python`, or a different path stays denied).

### Fixed

- **`setup check` no longer reports the kill switch from an unexpanded body token.** Step 4
  previously emitted `${user_config.disk_hygiene_enabled}` in the skill body with the rule
  "unexpanded or empty means default `true`", so a configured `false` (audit-only mode) whose
  token failed to expand was misreported as enabled, a false-negative on the safety-critical
  setting the check exists to verify. Current plugin docs state non-sensitive `${user_config.*}`
  values substitute in skill content, but a live run observed the token unexpanded, so body-token
  expansion cannot be relied on for a safety report. `check` now reports the probe's
  deterministic result with provenance, degrades honestly ("could not read the configured toggle;
  assuming default `true`") when no definitive read is possible, and treats the body token as at
  most a cross-check whose contradiction is reported rather than silently resolved. The `clean`
  skill's audit-only instruction likewise stops treating an unexpanded token as "unset = enabled"
  and resolves the toggle through the same probe; enforcement remains with the guard's
  runtime-substituted `--disk-hygiene-enabled` hook argument (0.4.4).

## [0.5.0]

### Added

- **Engine-level large-target scan gate.** A `scan` whose target resolves to the user home directory
  now returns `large-target-confirmation-required` (after a cheap top-level probe, no full walk)
  unless it carries `--max-depth` or the new `--confirmed-large-scan` flag, backing the former
  prompt-only `--max-depth 1` convention with a deterministic backstop so a forgotten bound cannot
  become an accidental unbounded whole-home walk. The Bash guard accepts the valueless
  `--confirmed-large-scan` in the exact scan shape.

## [0.4.7]

### Fixed

- **The `clean` skill now hands off git worktree checkouts to `/source-control:worktree`.** An audit
  of a repos root containing worktree checkouts (e.g. under `.worktrees/`) inventories each checkout
  and protects its tracked content and `.git` metadata, but the skill named no next step for the
  worktree lifecycle it does not own. The boundary list (and the README relationship list) now point
  at `/source-control:worktree status`/`cleanup` (if installed), run from the checkout's own main
  repository, since those actions manage the current repository's worktrees and take no target,
  extending the existing managed-state → named-handoff pattern. Discoverability only; no engine or
  safety behavior change. (#986)

## [0.4.6]

### Changed

- **Test isolation only, with no runtime behavior change.** The `run_guard_powershell` helper in
  `test_hygiene.py`, the enabled-PowerShell sibling of the three helpers sealed in 0.4.5, carried
  the identical unsealed input channel: it mocked `os.environ` to drive the kill switch but left `sys.argv`
  unpatched, so an ambient `--disk-hygiene-enabled` flag in the real test-runner invocation could
  override the env-var mock the test intends to exercise. It now patches `guard.sys.argv` to a
  clean, flag-free argv alongside its existing environment mock, matching the pattern the other
  four `run_guard*` helpers use, so the environment variable stays the sole channel under test.
  This completes the sealing left out of 0.4.5 for scope; standard `unittest`/`pytest`
  invocations never produced such argv, so it seals latent fragility rather than a live failure.

## [0.4.5]

### Changed

- **Test isolation only, with no runtime behavior change.** The `run_guard`, `run_guard_disabled`, and
  `run_guard_powershell_disabled` helpers in `test_hygiene.py` mocked `os.environ` to exercise the
  kill switch but left `sys.argv` unpatched. Since the guard reads `--disk-hygiene-enabled` from
  `sys.argv[1:]` before the environment fallback, a test runner whose real invocation argv happened
  to carry that flag could override the env-var mock and flip an expected `deny` to `ask`. Each
  helper now patches `guard.sys.argv` to a clean, flag-free argv alongside its existing environment
  mock, matching the pattern the `run_guard_enabled_argv` helper already established, so the
  environment variable stays the sole channel under test. Standard `unittest`/`pytest` invocations
  never produced such argv, so this seals latent fragility rather than a live failure.

## [0.4.4]

### Fixed

- **The `disk_hygiene_enabled` kill switch now actually blocks deletions in audit-only mode.**
  Setting `disk_hygiene_enabled=false` (audit-only mode) failed to prevent deletions in two
  independent ways, both fixed here.
  - The PowerShell lane never consulted the kill switch: `destructive_guard.py` routed `PowerShell`
    calls to `powershell_decision` and returned before the enabled gate was computed, so flagged
    deletion spellings (`Remove-Item`, `rm`, `del`, `::Delete`, recycle-bin calls) still returned
    `ask`, and could be approved, even with execution disabled. The enabled gate is now resolved
    before the tool-name branch and threaded into `powershell_decision`, which denies flagged
    deletions in audit-only mode and only prompts (`ask`) when execution is enabled.
  - The kill switch was inert under the env-injection failure: the guard read
    `CLAUDE_PLUGIN_OPTION_DISK_HYGIENE_ENABLED` from the hook process environment and defaulted to
    enabled when absent, but the runtime does not inject plugin env vars into a skill-frontmatter
    hook's environment, so a configured `false` was silently overridden to enabled. The `clean`
    skill's hook now passes the configured value as a runtime-substituted
    `--disk-hygiene-enabled ${user_config.disk_hygiene_enabled}` argument, since inline placeholder
    substitution resolves in exec-form hook `args` where environment injection does not, and the
    guard reads the kill switch from that argument, honoring the environment variable only as a
    fallback. When no channel supplies a value the guard still fails safe to enabled (guard active,
    every mutation gated behind the final human prompt). This mirrors the `--authorized-data-root`
    argv mechanism.

## [0.4.3]

### Fixed

- **The `clean` skill's destructive-safety guard now launches via a resolvable `python3`.** The
  PreToolUse hook ran in exec form via the unqualified interpreter `python`, which stock macOS and
  many Linux distros do not ship (only `python3`). Because Claude Code treats a failed hook launch
  as a non-blocking error, an unresolvable `python` fails the guard open, so `rm -rf`, engine `apply`,
  and other destructive shapes stop being intercepted on the very POSIX hosts the safety model
  relies on, and a legacy `python` 2.x resolving first would crash the guard on modern syntax. The
  hook now names `python3`. A new regression test (`test_skill_hook_interpreter_is_python3_and_resolves`)
  locks the config at `python3` and probes that a runnable `python3` reports a 3.11+ interpreter.
  Enforcement remains bounded by resolution: on a host without a resolvable `python3` the launch
  still fails open on the manual PowerShell deletion lane (engine `apply` is already unsupported on
  Windows/macOS), so the per-path human approval that lane already requires and the consumer's
  baseline permission policy stay the backstop, and `/disk-hygiene:setup check` reports interpreter
  resolution. (#380)

## [0.4.2]

### Fixed

- **The `clean` skill's step 2 now defines "suspicious" for home-directory targets.** A prior
  fix covered the `tmp_*` hint-glob gap but left two findings open: an unhinted agent-session
  status file has no shared name shape to glob, and SKILL.md never said what "suspicious"
  meant for an unhinted entry. Both are the same gap: the scan snapshot already records every
  walked entry with a possibly-empty `hints` list, so the data was always there, just never
  triaged. Step 2 now instructs the model to treat any loose root-level entry at a user-home
  target that is not in `protected_exact_names` and does not match a recognizable app/config
  convention as suspicious, closing the triage gap without inventing a fabricated
  baseline-policy.json glob for a naming pattern the evidence doesn't support. (#287)

## [0.4.1]

### Fixed

- **The skill-frontmatter guard now receives its authorized data root.**
  `destructive_guard.py` read the authoritative data root only from the
  `CLAUDE_PLUGIN_DATA` environment variable, which the runtime does not inject
  into a skill-frontmatter hook's process environment. As a result `--data-root`
  never validated and the `scan`/`preview`/`apply` engine lane failed closed on
  every guarded invocation, on all platforms. The `clean` skill's hook now
  passes the root as a runtime-substituted `--authorized-data-root
  ${CLAUDE_PLUGIN_DATA}` argument, since inline placeholder substitution resolves in
  hook arguments where environment injection does not, and the guard reads its
  authority from that argument, honoring `CLAUDE_PLUGIN_DATA` only as a fallback.
  The security property is unchanged: the authority is a runtime-substituted
  value the model cannot forge, validated against the model-supplied
  `--data-root`. The unsubstituted-placeholder fallback matches only the exact
  `${CLAUDE_PLUGIN_DATA}` token, so a real data-root path that merely contains
  the `${` sequence is preserved as the authority instead of being discarded.

## [0.4.0]

### Added

- **`/disk-hygiene:setup` skill on the uniform contract** (fleet conformance
  wave, dim 8). `check` reads the clean skill's bundled scripts as the source
  of truth and probes Python 3.11+, conditional Git, the current OS family's
  documented lane (Linux `lsof` and macOS audit-only reported as INFO), and
  the effective `disk_hygiene_enabled` toggle. `apply` is guidance-only with
  no write path; toggle guidance states `--config`'s fresh-install-only
  semantics. A disabled toggle downgrades prerequisite FAILs to INFO.

## [0.3.0]

Fixes driven by a live Windows user-profile audit where the engine was unusable through its
sanctioned lane and the guard's protections did not cover the platform's primary shell.

### Added

- `--data-root` on scan, preview, and apply. The Bash guard validates the value against the
  `CLAUDE_PLUGIN_DATA` its own hook process received (the runtime exports it to hook processes but
  not to shell tool subprocesses, so the engine could previously never find its generated-state
  root through the guarded lane) and discloses the authorized value in denial guidance alongside
  the interpreter path. Absent hook authority the flag fails closed; the environment variable
  remains honored as a fallback.
- `--max-depth` bounded scans. Directories at the cutoff are recorded in `truncated_paths`,
  reported as coverage gaps, and blocked from plans by a new `truncated-not-inventoried` preview
  blocker. This makes a profile-root audit possible: the previous all-or-nothing walk exceeded the
  250k entry cap on any real home directory before reaching a single loose file.
- PowerShell guard lane (matcher now `Bash|PowerShell`): engine invocations from PowerShell are
  hard-denied (Bash stays the only engine lane), and known deletion spellings / .NET Delete calls
  surface a final human permission prompt instead of executing silently. Read-only support work
  passes through untouched.
- Documented unsupported-platform manual handoff: on Windows/macOS, after the same exact-list
  human approval as the engine lane, removal proceeds manually with per-path revalidation and
  reversible (Recycle Bin / Trash) deletion preferred.
- Scan progress heartbeat to stderr every 25k entries; the entry-cap error now suggests
  `--max-depth`.
- `os_autoclean` advisory is computed before the walk and included in scan failure payloads, so a
  capped profile scan still surfaces the Storage Sense / systemd-tmpfiles recommendation.
- Baseline hints for `tmp_*` (medium ceiling) and `scratch*` (low ceiling) artifacts.

### Changed

- Generated-state error messages name the `--data-root`/`CLAUDE_PLUGIN_DATA` pair instead of the
  environment variable alone.
- **Execution kill switch migrated to native `userConfig`** (the fleet-wide kill-switch
  doctrine ruling): the `disk_hygiene_enabled` boolean (default `true`) now gates the clean
  skill's execution tiers, read by the skill-scoped guard through the native
  `CLAUDE_PLUGIN_OPTION_DISK_HYGIENE_ENABLED` hook-process mirror. Configure with
  `/plugin configure disk-hygiene` or `claude plugin install --config`.
- **BREAKING:** the `HOOK_DISK_HYGIENE_ENABLED` environment variable is retired and no
  longer read. Zero-config behavior is unchanged (execution allowed).
