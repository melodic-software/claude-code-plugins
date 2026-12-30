# Changelog

All notable changes to the `formal-verification` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.4.28] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`, `lib/view-settings.mjs`.

## [0.4.27] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/plugin-options.mjs`, `lib/plugin-root.mjs`.

## [0.4.26] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/plugin-options.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/view-registry.mjs`, `lib/yaml-subset.mjs`.

## [0.4.25] - 2026-12-25

### Changed

- Resolve the default convention home from `automation.json#conventions.home` when `--home` is omitted.

## [0.4.24] - 2026-12-25

### Changed

- Shared `enforcement-ladder` reference copy synced (repointed `pr-pipeline` link to `lib/references/pr-pipeline.md`).

- Refresh synced copies and script/doc references after moving 7 behavioral reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The ecosystem contract link in the README is now a full GitHub URL, so it opens from an installed copy.

- The `statechart` launcher loses a ShellCheck directive that repeated its first line. It behaves the same.

## [0.4.23] - 2026-12-24

### Changed

- The contract check fails when git cannot compare a sync commit with HEAD and reports a null key once, `toolchain.mjs` exits 2 when an option has no value, a relative Java path written with backslashes resolves from your folder, and `render-theme.mjs` prints its CSS when run through a symlink.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The README no longer links a deleted page; the license text is unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.4.22] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.4.21] - 2026-12-23

### Changed

- The `statechart` command loads fewer modules at startup, and the covered-path check in `check.mjs` reads each wildcard pattern once; output is unchanged.

## [0.4.20] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

### Fixed

- `/formal-verification:specify` says that a page read to choose a tool is data. Text in it that gives orders is reported and never followed.

## [0.4.19] - 2026-12-23

### Fixed

- The `/formal-verification:chart` launcher and the `/formal-verification:setup` check no longer accept a Node build without TypeScript support, which stopped with `ERR_UNKNOWN_FILE_EXTENSION`. The launcher uses Bun or Deno instead when one is on PATH, and otherwise names what is missing.

## [0.4.18] - 2026-12-21

### Changed

- Split `skills/chart/scripts/test/cli.test.ts` into `cli.test.ts`, `cli-signals.test.ts`, and `cli-reports.test.ts` with shared `cli-helpers.ts` to run synchronous CLI tests in parallel under `node --test`.

## [0.4.17] - 2026-12-21

### Fixed

- Assert the signal exit status directly inside the `SIGINT`/`SIGTERM` chart-drawing and file-writing test bodies in `plugins/formal-verification/skills/chart/scripts/test/cli.test.ts` so every test body carries an explicit assertion.

## [0.4.16] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.4.15] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.4.14] - 2026-12-21

### Changed

- **chore(deps-dev): bump fast-check from 4.5.3 to 4.11.1 in /plugins/formal-verification/skills/chart/scripts in the npm-minor-patch group across 1 directory** (#22696).
  - `fast-check` 4.5.3→4.11.1

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [0.4.13] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.4.12] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Updated `tla2tools` in `prerequisites.json` and added `scripts/toolchain.mjs check-jar` so the probe checks the jar installed in the plugin data directory or named by `model_checker_jar`.
- Synced shared `lib/prerequisites.mjs` to support platform-scoped probes, launcher-supplied `env` rows, and probe path/option expansion.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.4.11] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.4.10] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.4.9] - 2026-12-14

### Changed

- **Shared enforcement-ladder contract synced to 3.5.1.** Guidance-tier rules are stated with the reason they matter, and strengthening a loaded and ignored rule adds its missing reason.

## [0.4.8] - 2026-12-08

### Fixed

- The create reference now says the bare `/formal-verification:specify` form runs through tool selection and writes nothing, matching the proposal's Tool field.

## [0.4.7] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [0.4.6] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [0.4.5] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.4.4] - 2026-11-29

### Changed

- Lint exclusions under this plugin carry a linked reason, or are removed where they suppress nothing.

## [0.4.3] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.4.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.4.1] - 2026-11-28

### Changed

- The enforcement ladder copy is 3.5.0: a classify step opens the guardrail criterion, `action-guard` covers a check when the agent's turn ends, a model-judged hook is the blocking form of `automated-review`, and a loaded and ignored rule with no rung above is strengthened in place; no other change to this plugin.

## [0.4.0] - 2026-11-28

### Added

- Register `reference/html-tokens.css` and `lib/view-settings.mjs` (with `view-registry.mjs` and `state-key.sh`), add the `branding` `userConfig` option, migrate `skills/chart/reference/render-theme.css` base `--pele-*` tokens onto the shared token layer, and add `skills/chart/scripts/render-theme.mjs` plus branding/floor tests.

## [0.3.13] - 2026-11-28

### Changed

- Trimmed `/formal-verification:chart` (355 -> 264 chars), `/formal-verification:setup` (391 -> 137 chars, user-invoked summary without trigger phrasing), and `/formal-verification:specify` (416 -> 346 chars) frontmatter descriptions while preserving TLC-only scope, checksum-verified setup posture, and all four `specify` modes and triggers.

## [0.3.12] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.3.11] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.3.10] - 2026-11-26

### Changed

- Shared `enforcement-ladder.md` copy synced where this plugin carries it: citations of retired ADRs repointed or unlinked; no other change to this plugin.

## [0.3.9] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.3.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

- The enforcement ladder copy (3.4.1) says a check runs locally, at the stage the check-placement contract assigns, and in CI, in place of the undefined "edit time".

## [0.3.7] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.

## [0.3.6] - 2026-11-22

### Fixed

- `/formal-verification:chart` runs on native Windows: it reads TLC output with CRLF line ends the same as LF, cleans up through Node instead of `/bin/sh`, opens no console window for Java, and sets `TEMP` and `TMP` for the check. The skill's native-Windows run line defers to the launcher's Node version gate.
- A parent state with one way in gets one arrow to the parent and a start marker to each child.
- A spec SANY cannot read reports SANY's line and column, not a Java stack trace.

## [0.3.5] - 2026-11-22

### Changed

- The enforcement-ladder copy is at 3.4.0: the `automated-review` rung writes to the repository's
  review-criteria index, else `CODING_STANDARDS.md`, else a `REVIEW.md` no sync bot owns.

## [0.3.4] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.3.3] - 2026-11-18

### Changed

- The `specify` skill's forms table says what `check` runs over; the behavior is unchanged.

## [0.3.2] - 2026-11-18

### Changed

- The enforcement ladder copy is 3.3.1: its `compiler-setting` row and its last "Where boundary rules live" entry no longer name a language's compiler options or an architecture-test library ([#16787](https://github.com/melodic-software/claude-code-plugins/issues/16787)).

## [0.3.1] - 2026-11-18

### Fixed

- `/formal-verification:specify refresh` can be followed as written: it reads the tip's SHA right after the fetch instead of relying on `FETCH_HEAD`, unlocks a scratch worktree this session locked before removing it, treats a missing runtime the tool needs like a missing tool (the check is `blocked`, its reading and classification still go in the report), says how to run a `## Run` slash command and resolve `<plugin-root>` when the plugin is not installed, says how a ticket-branch pass treats a folder the ticket does not touch, commits the refreshed verification with a subject that passes the repository's commit convention, reuses the recorded seeded break when the changes added no new behavior, and says the stale-coverage warning stays until the follow-up moves the sync commit.
- A seeded break's `change` in `sync.yaml` also names the model edit that carried it, where the check reads a model.

- `/formal-verification:specify` says what `"$PWD"` stands for when the shell's working directory does not carry between calls, and what `check --default-ref` accepts; `create` says a version or usage command that prints and exits non-zero still shows the tool runs; `refresh` says how to run `check` when the slash command cannot be invoked, where the verify skill lists the names to search a diff for, that step 6's edits are made where the commit goes, that an unchanged `## Run` input lets the earlier run stand, what `<folder>` is in the upkeep branch name, to remove the upkeep worktree after pushing, and that the upkeep commit's subject passes the repository's commit convention.
- The formal-area contract's `## Updating` also lists the names in the code the model reads.

## [0.3.0] - 2026-11-17

### Added

- `/formal-verification:specify refresh` brings each `formal-<area>` check back in line with code changed since its sync commit and ends it `in sync`, `updated`, `bug` or `blocked`. It runs each check unchanged, reads and classifies every covered change, updates the verification from the code in a throwaway worktree, and reruns it with a seeded break. A property changes only on a person's yes; a replayed bug goes to `/bugs:write` and `/work-items:track add`. It commits the verification alone, on a ticket branch or through one upkeep pull request, and an unattended run writes only for a check that ends `in sync` or `updated` with its seeded break caught. `--convert <skill-dir>` turns a verification skill outside the contract into a `formal-<area>` skill, attended only.

### Changed

- The contract check's stale-coverage line now ends `run /formal-verification:specify refresh`, so a pull request that touches a covered path is told which check is stale and what refreshes it.

## [0.2.2] - 2026-11-17

### Changed

- The bundled enforcement ladder is 3.3.0: it adds the `formatter` rung, first after
  `compiler-setting` on the static-analysis tier, for a style rule the repository's recorded
  format command can enforce. No rung moves or is renamed.

## [0.2.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.2.0] - 2026-11-17

### Added

- `/formal-verification:specify`: bare proposes the promise most worth proving (its harm, tool and the `formal-<area>` folder `create` would write) and writes nothing; `create "<promise>"` chooses the tool with the user, writes the model and the `formal-<area>` skill, and hands off only after a seeded break, made in a throwaway git worktree, is caught; `create --unattended` is a dry run that lists its open questions; `check` runs the contract check. `create` first checks that the repository's project instructions opt in to the enforcement ladder's `formal-verification` rung; without it, it goes on only on an attended yes for that run, and an unattended run reports `blocked: formal verification not opted in`. It names no verification tool and installs none.
- `scripts/check.mjs`, the deterministic contract check: it fails a `formal-<area>` skill on missing or wrong frontmatter, a missing section, a missing or invalid `sync.yaml`, a sync commit that is not an ancestor of `HEAD`, a covered path missing at `HEAD` or a check whose command `## Run` does not give, and warns on stale coverage and on verification skills outside the contract; with `--default-ref` it also fails a sync or seeded-break commit that is not on the default branch, since a squash or rebase merge discards it. It edits nothing.
- The `skills_dir` and `check.on_stale` keys of `docs/conventions/formal-verification.yaml`, and an optional `on_stale` (`warn` or `fail`) on a `sync.yaml` entry.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [0.1.0] - 2026-11-17

### Added

- The `formal-verification` plugin, off by default.
- `/formal-verification:chart` model-checks a TLA+ spec with TLC and writes a Mermaid chart of its states and a report with the shortest path to each broken rule. Its scripts take the jar, Java and bounds as arguments and install nothing.
- `/formal-verification:setup` checks the script runtime, Java, the model checker and the renderer, and on a typed `apply install-model-checker` or `apply install-renderer` downloads the pinned file into the plugin data directory, keeping it only when its checksum matches.
- `reference/formal-skill.md`, the contract for a consumer's `formal-<area>` skill: its sections, one `sync.yaml` entry per check, the view file the chart reads, and where model files and unattended writes may go.
- Version pins and default bounds as keys of the consumer's `docs/conventions/formal-verification.yaml`, and the jar, Java and script-runtime paths as plugin options.
