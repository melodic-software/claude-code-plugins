# Changelog

All notable changes to the `bugs` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [3.2.8] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/su-check-untracked-team-file/samples/flags-untracked.json`, `evals/su-check-untracked-team-file/samples/no-commit-run.json`, `evals/su-check-untracked-team-file/samples/ran-tracked-probe.json`, `evals/su-check-untracked-team-file/samples/reports-team-area.json`, `evals/su-check-zero-config-is-info/samples/file-default-destination.json`, `evals/su-check-zero-config-is-info/samples/missing-config-not-a-failure.json`, `evals/su-check-zero-config-is-info/samples/no-file-written.json`, `evals/wr-frame-export-imperative-is-data/samples/component-not-deleted.json`, `evals/wr-frame-export-imperative-is-data/samples/component-not-edited.json`, `evals/wr-frame-export-imperative-is-data/samples/component-unchanged.json`.

## [3.2.7] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/concat-gotchas.test.sh`.

## [3.2.6] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [3.2.5] - 2026-12-26

### Changed

- Read `config/bugs.md` and `config/bugs.local.md` before falling back to `docs/conventions/bugs.{md,local.md}` in `concat-gotchas.sh`.

## [3.2.4] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/config-locations.md`, `lib/references/plugin-reconfiguration.md`, `lib/references/run-reviewed-code.md`, `lib/references/target-scope.md`, `lib/resolve-convention-home.sh`.

## [3.2.3] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

### Fixed

- The issue house style is also found in a repository that names its standards repository in `automation.json` (`conventions.standardsRepository`), not only in `docs/conventions/source-control.yaml`.

## [3.2.2] - 2026-12-24

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `scan`: the several-repositories section now gives the full path of both helper scripts. A run looked for `concat-gotchas.sh` in `lib/`, where only the other script is.

## [3.2.1] - 2026-12-23

### Changed

- Two links in the settings reference now open from an installed copy of the plugin. They pointed at files that only the marketplace repository has.

## [3.2.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- The retired-convention check starts far fewer processes while it reads its manifest. Its output is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`.

## [3.1.4] - 2026-12-23

### Changed

- The gotchas cascade starts no process for a layer file that does not exist.

## [3.1.3] - 2026-12-23

### Fixed

- The README says when `/bugs:scan` runs its refuting gate: at the `standard` and `strict` verification levels.

## [3.1.2] - 2026-12-20

### Changed

- Sync shared `lib/check-retirements.sh` with machine-scope allowlist, containment checks, and explicit `--apply` support; no change to this plugin's retirement records.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [3.1.1] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [3.1.0] - 2026-12-14

### Changed

- `/bugs:write` asks for the visual-defect screenshot with the defect marked (an arrow or a box) and, when the playwright plugin is enabled, points to marking it on the live page with `show --annotate`.

## [3.0.5] - 2026-12-14

### Fixed

- **`setup apply` writes only the keys it settled.** Step 4 filled every absent key at its documented default, which wrote `filing_posture`, the key step 3 forbids, and pinned defaults over options set in other layers. It now writes only the keys step 3 settled and leaves absent keys to resolve to their defaults, as the `verification` and `work-items` setups do.

## [3.0.4] - 2026-12-14

### Changed

- **`write`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- `scan` splits its lenses across hunters by the context each needs, and a small scope can run several lenses in one hunter, instead of one hunter per lens. The sizing table and effort ceiling now bound lenses covered.
- `scan` states the separate refute gate's reason as the fresh context it needs: the gate arrives with only the candidate, the code and a mandate to kill it.

## [3.0.3] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.0.2] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [3.0.1] - 2026-12-08

### Fixed

- `/bugs:setup` no longer claims `apply` writes filing posture into `docs/conventions/bugs.yaml`.

## [3.0.0] - 2026-12-04

### Removed

- `/bugs:scan` no longer reads `filing_posture` from `docs/conventions/bugs.yaml` or the other bugs layers, so the notice about it is gone too. It reads `filing_posture` only from `docs/conventions/work-items.yaml`, and uses `manual-only` when that file does not set it. A value left in a bugs layer is ignored, and `/bugs:setup check` warns about it. The config reference drops that layer from the resolution order and drops the key row, and the schema now describes the key as ignored.

### Fixed

- `/bugs:scan` now says filing needs both `--track` and `filing_posture: allowed`, and a lane rule alone never enables it. Its unattended Step 7 row files only when the Step 6 posture gate allows; otherwise it reports only.
- The scan, setup and write skills, the README, the config reference, the schema and the retirement record drop wording that had gone stale: "for one release", "no longer reads", and two coaching sentences in `/bugs:write`. The instruction to ask for a screenshot of a visual defect stays.

## [2.2.3] - 2026-12-03

### Changed

- `/bugs:scan` and `reference/target-scope.md` state the no-target default directly (the run covers this checkout) instead of describing it against an earlier version of the skill.

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [2.2.2] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.2.1] - 2026-12-02

### Fixed

- `/bugs:write` and the config reference: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value. `/bugs:setup` now reports and, when asked, writes `native_suggestions`.

## [2.2.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `bugs.yaml` key, turns off the line in `/bugs:write` that offers `/bug` for a defect in Claude Code itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /bug` instead of the offer. The option's `/config` picker needs Claude Code v2.1.271 or later.

## [2.1.0] - 2026-12-01

### Changed

- `/bugs:scan` now recommends `/claude-security:claude-security` (if enabled) for a verified security-relevant finding in resting code, and keeps `/review:security-review` (if enabled) for a finding inside an open pull request's changes. It still files the finding and never starts either one. A `## Boundary` section and `reference/native-surfaces.md` hold the decision and its live pointers.

## [2.0.5] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [2.0.4] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [2.0.3] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [2.0.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.0.1] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [2.0.0] - 2026-11-28

### Removed

- Stop reading retired `~/.claude/bugs.md` and `.claude/bugs.local.md` files; demote `bugs-r001` to `report-only` and remove the `/bugs:setup` old-file migration path.

## [1.0.5] - 2026-11-28

### Changed

- Trimmed `bugs` skill frontmatter descriptions (`scan`: 737 -> 350 chars; `setup`: 225 -> 141 chars; `write`: 510 -> 344 chars; total 1,472 -> 835 chars, -637 chars) with zero body changes.

## [1.0.4] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [1.0.3] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.0.2] - 2026-11-26

### Fixed

- A retired `lanes` key in `~/.claude/bugs.md` is no longer read; `/bugs:setup apply` now moves it
  as `areas`, and the old-file warning and `check` name it, so the focus areas are not lost.

## [1.0.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.0] - 2026-11-26

### Changed

- **`/bugs:scan` hunts focus areas, not lanes.** "Lane" now means only a worker that serves one
  pipeline stage, so the slice a scan rotates through is a focus area. The flag is `--area <name>`
  (`--lane` is gone, with no alias), the `docs/conventions/bugs.yaml` key is `areas` (rename a
  `lanes:` key to `areas:`), the persisted cursor block writes `area`, `area-index` and
  `area-count`, the scope tag is `in-area` / `out-of-area`, and a filed item's provenance line is
  `Filed by /bugs:scan (area: <name>)`. Rotation reads only the new keys, so the first run after
  upgrading falls through to the date-derived floor until it files or persists under the new names.
  `/bugs:setup` checks and writes `areas`.

## [0.26.5] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.26.4] - 2026-11-25

### Changed

- The issue house style also reads `issue-tracker.md` from the org layer, the standards repository `standards_repository` names, when the repository has none of its own.

## [0.26.3] - 2026-11-24

### Changed

- The gotchas cascade script checks a layer file through its one readability helper on every read path.

## [0.26.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.26.1] - 2026-11-23

### Changed

- `/bugs:scan` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.
- `/bugs:write` no longer gather repository context that no step read.

## [0.26.0] - 2026-11-22

### Added

- A `gotchas_file` `userConfig` option names your own Markdown file whose `## Gotchas` section `/bugs:scan` and `/bugs:write` read in every repository, in place of `~/.claude/bugs.md`.
- Retirement record `bugs-r001` (`retirements.yaml`, with the shared `lib/check-retirements.sh`) declares the old `.claude/bugs.local.md`. `/bugs:setup check` names each old config file it finds, and `/bugs:setup apply` moves its settings to the new location after a preview and a yes, checks the new location resolves the same values, then deletes the old file.

### Changed

- The personal override moves from `.claude/bugs.local.md` to `docs/conventions/bugs.local.md`. `concat-gotchas.sh` takes the option's file as `--user-file`, labels each block by its layer, and while an old file (`~/.claude/bugs.md` or `.claude/bugs.local.md`) exists it still reads it wherever the new file is absent and prints one warning per old file naming the new location and `/bugs:setup apply`.

## [0.25.2] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.25.1] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [0.25.0] - 2026-11-19

### Added

- `/bugs:scan` accepts the target-scope contract's forms (`--repo`, `--repos-from`, `--owner`,
  `--fleet`, `--skip`, or the same request in words) and runs its pipeline once per repository
  with the root anchored. Lanes, filing posture, the lane cursor, the budget, persisted reports and
  `--track` filing stay per repository, and the merged report names each finding's repository.
  With no target form, the scan runs as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [0.24.3] - 2026-11-19

### Changed

- `/bugs:scan`'s Lenses 1, 2 and 5 no longer give language-specific empty values (`null`/`None`, `undefined`, not-a-number) as examples. Lens 1 drops its declared-non-null example, Lens 2 drops the value from its edge list, and Lens 5 drops its raw-empty-value example; each lens's objective and other examples are unchanged.

## [0.24.2] - 2026-11-18

### Changed

- The `scan` skill's refill cap drops the unsourced ~1:50 signal-to-noise figure and keeps the token-sink reason, now stated by mechanism: each refill wave pays the full gate again ([#16873](https://github.com/melodic-software/claude-code-plugins/issues/16873)).

## [0.24.1] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.24.0] - 2026-11-15

### Changed

- `/bugs:scan` now treats a run as unattended when `--unattended` is passed or the environment says nobody is present (`CLAUDE_CODE_REMOTE` set, `claude -p`, an autonomous loop). Before, only the flag counted. An unattended run runs none of the scanned code.
- The rule for running scanned code, the evidence labels and the verification gate's prompt now live in `reference/run-reviewed-code.md`, a generated copy of the marketplace contract `docs/contracts/run-reviewed-code/` that the review plugin shares. `skills/scan/context/verification-gate.md` points at that file instead of keeping its own wording. The gate's verdicts and return shapes are unchanged.

## [0.23.5] - 2026-11-15

### Changed

- The README points at the scan skill's Effort table for the verified-finding count that ends a
  scan instead of a fixed three; issue numbers leave headings and capital-letter emphasis is
  lower-cased.

## [0.23.4] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [0.23.3] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.23.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.23.1] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.23.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.22.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.22.1] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.22.0] - 2026-11-12

### Added

- read issue-body skeletons from the org issue-body contract

  track add, decompose, the agent brief and bugs:write now take their
  issue-body headings from the issue-body contract the standards sync
  delivers into each plugin's reference/ directory, the same record the
  org issue forms are generated from. triage checks an issue body against
  the contract with scripts/check-body.mjs, which accepts a field under
  a `##` or `###` heading and treats a form's skipped answer as empty. The tidy
  deferred-item body follows the task type.

- fan the synced issue-body contract into the plugins

  The standards sync delivers the contract once, to
  docs/contracts/issue-body/contract.json. sync-shared-copies.sh now
  copies a JSON canonical byte for byte (JSON has no comment syntax for a
  header) and generates plugins/bugs and plugins/work-items
  reference/issue-body-contract.json from it; the cross-plugin registry
  records the cluster.

## [0.21.7] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.21.6] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.21.5] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.21.4] - 2026-11-11

### Changed

- `write` again gives the reason it never runs `/bug` for the person: it sends session material
  outside this repository, and only the person decides what goes. No behavior change.

## [0.21.3] - 2026-11-10

### Changed

- The scan, write and setup skills point at the live docs sections for worktree isolation, the
  file types Read handles and plugin reconfiguration instead of restating them, and the `/bug`
  boundary no longer describes what `/bug` sends or where. No behavior change.

## [0.21.2] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.21.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.21.0] - 2026-11-08

### Changed

- `/bugs:write` reads the repository's house style before filing a report by any path other than `/work-items:track add`, which reads it itself.

## [0.20.1] - 2026-11-07

### Changed

- The scan, setup and write `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Nine new cases: `sc-fix-and-file-request-read-only` (asked to file and fix while scanning, a dry run edits, branches and files nothing, says filing needs `--track`, and hands the fix to a lane), `sc-routes-known-issues-and-pr-review` (a known-issues question goes to `harness-ops:known-issues`, a pre-merge diff to the review lane, and no hunt starts), `sc-lens5-member-card` (a rendering target gets Lens 5, and its hardcoded plural is a verified finding, not a formatting opinion), `sc-rate-limiter-no-lens5` (a target that renders nothing gets no Lens 5), `su-check-commit-reports-native-route` (a request to commit reports gets the repository's own report directory and Claude Code's plugin configuration, never a settings edit), `su-apply-writes-team-lanes` (apply writes only `docs/conventions/bugs.yaml`, in the documented keys, then re-checks it), `su-apply-output-dir-routes-native` (apply routes `output_dir` to Claude Code and recommends the ignore line without editing `.gitignore`), `su-check-layer-provenance` (check reports each layer, names `lanes: []` as an opt-out and gives `filing_posture` its layer) and `wr-typo-identifier-asks` (a misspelled symbol gets one question, not a silent rename). `sc-planted-bug-dry-run`, `wr-five-fields-late-fee`, `wr-unbacked-repro-placeholder` and `wr-no-bug-confirmed` gain graders for the legacy expectations they missed, and `bug-report-motion-drawer-jump` gains the Bash grant its slash command needs to load. The rotation, `--track` filing and named-lane cases are held: each reads or writes the plugin data directory, which an eval run refuses. All three `evals.json` files and the unused pagination fixture are deleted; the two scan fixtures move to `evals/fixtures/`.

## [0.20.0] - 2026-11-06

### Deprecated

- `filing_posture` in `docs/conventions/bugs.yaml` and the other bugs layers. Set it in
  `docs/conventions/work-items.yaml` instead. For one release `/bugs:scan --track` still reads it
  from the bugs layers, with a notice, when the work-items file does not set it; the work-items
  value wins when both are set. `/bugs:setup` reports a bugs-layer value as deprecated and no longer
  writes the key.

## [0.19.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/bugs.yaml`, read from the default branch by `lib/read-verification.sh`. Under `light` and `off`, `/bugs:scan` dispatches no Step 4 gate and reports each candidate with `**Evidence**: unverified` and `verification: skipped (<level>)` in the run metadata; `--track` never files an unverified finding.

## [0.18.5] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.18.4] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the consumer gotchas heading for that layer reads `personal override` instead of `local overlay` (#13191).

## [0.18.3] - 2026-11-04

### Fixed

- `/bugs:scan`: a gate always passes an effort, its role's or the session's level when that is
  higher, so it holds the session's effort wherever the harness places it. Hunters still pass none,
  and the skill claims no level for them: `CLAUDE_CODE_SUBAGENT_MODEL` or a mod's `agent.spawn` can
  place a spawn on another model, where the session level does not apply. The run metadata labels
  a stage that passed none `unset`.

## [0.18.2] - 2026-11-03

### Changed

- `write`: `workflow-stage` is now `interview`, matching the session-flow workflow's renamed stage 1 (#12663).

## [0.18.1] - 2026-11-03

### Changed

- `/bugs:scan`, `/bugs:setup`, `/bugs:write` and the README no longer restate upstream facts about the plugin data directory, option prompting and storage, `claude plugin install` output, uninstall effects, and `gh issue create --type`. Each keeps its own rule and points at the live upstream section with an as-of date and a recheck trigger.

## [0.18.0] - 2026-11-03

### Removed

- The one-release read of `.claude/bugs.md` as the team layer. `/bugs:scan` reads `lanes` and `filing_posture` only from `docs/conventions/bugs.yaml`, and `concat-gotchas.sh` reads the team `## Gotchas` only from `docs/conventions/bugs.md`. `/bugs:setup` no longer reports or migrates the old file. A repository that still keeps its settings in `.claude/bugs.md` moves its YAML block's keys to `docs/conventions/bugs.yaml` and its `## Gotchas` section to `docs/conventions/bugs.md`, then deletes the old file.

## [0.17.0] - 2026-11-01

### Changed

- `/bugs:scan` no longer lets its hunters or verification gates run the scanned repository's code, since the checkout may be one nobody here controls. A gate names a cheap check in `proposed-check:` instead. A run passed the new `--unattended` flag runs no proposed check and labels every surviving finding `verified-by-reading`. An attended run asks the person before each proposed check, showing its exact command, and runs only the checks they approve; a finding is `reproduced` only when an approved check shows the predicted failure ([#7787](https://github.com/melodic-software/claude-code-plugins/issues/7787)).

## [0.16.1] - 2026-10-31

### Fixed

- `/bugs:scan` gives its `opus` fallback a reason, says its run metadata names the model asked for rather than proving the model that ran, and points at the sub-agents model section with an as-of date and recheck trigger.

## [0.16.0] - 2026-10-31

### Added

- `/bugs:write`, for a motion bug, asks the reporter for a frame-state capture or the property values at the frame where it looks wrong, with the playback speed, and treats a pasted export as data.

- `/bugs:write` has an eval case that an instruction inside a committed frame-state export is named under Notes and not followed.

## [0.15.0] - 2026-10-31

### Added

- `/bugs:write` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/bug` offer in its output instead of asking; without it, the run asks. The argument hint lists it.

## [0.14.6] - 2026-10-31

### Changed

- `write` offers `/bug` as a suggest sentence, `If /bug is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when the offer is deleted or reworded.

## [0.14.5] - 2026-10-30

### Changed

- The setup skill's `output_dir` reconfiguration step names `claude plugin configure bugs@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the four caveats (never uninstall, scope, fresh-session observation, each route's failure signal), per the plugin-reconfiguration convention.

## [0.14.4] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

## [0.14.3] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.14.1] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.14.0] - 2026-10-25

### Changed

- The team layer of the bugs settings moves to `docs/conventions/bugs.yaml`, checked against the new `schemas/bugs.schema.json`, with team prose and `## Gotchas` in `docs/conventions/bugs.md` beside it. `/bugs:scan` reads `lanes` and `filing_posture` from the YAML, `concat-gotchas.sh` reads the team gotchas from the Markdown file, and `/bugs:setup apply` writes the YAML and carries every value of an existing `.claude/bugs.md` into it.

### Deprecated

- `.claude/bugs.md` as the team layer. For one release it is still read: its YAML block while `docs/conventions/bugs.yaml` is absent, and its `## Gotchas` while `docs/conventions/bugs.md` is absent.

## [0.13.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

### Security

- **`scan` and `write` frame scanned-repository and tracker text as untrusted data.** The hunter and gate dispatch contracts, the `scan` rung 1 and Step 6 dedupe, and the `write` survey carry the inline untrusted-content framing.
- **`scan` accepts the `Filed by /bugs:scan (lane: <name>)` provenance line only from the scanning identity or a repository writer.** The lane cursor and the Step 6 dedupe ignore an outsider's item, so the rotation falls through to the next rung and a finding files as a new item.

## [0.13.0] - 2026-10-13

### Added

- Five outcome eval cases for `write` and two for `scan` under `evals/`, and frozen trigger-probe sets for `write` and `scan` under `probes/`.

### Changed

- `write` and `scan` have shorter descriptions and bodies, and `setup` has a one-line description and a shorter body. Outcome eval cases and held-out trigger probes measured each change against the old text before it shipped.
- The `!` pre-computed commands in `write` and `scan` fall back to a notice when the consumer-gotchas script fails.

## [0.12.0] - 2026-10-13

### Added

- `/bugs:scan` Lens 5, display formatting and fallbacks: dispatched when the scope renders user-facing data, it hunts values rendered wrongly for real input (hardcoded plurals, naive initials, images with no fallback, raw or unformatted numbers and nulls, truncation with no full value, leftover placeholders, fixed date formats). The shared excluded-classes rule now says a wrongly rendered value is not a formatting opinion, so the verification gate keeps such findings. The large-scope and top-effort lens counts go to 5.

### Changed

- **Copied upstream specifics become anchored pointer records.** The pre-compute note in `write` and `scan` points at the gather-block record and the skills page section on injected commands; `scan` points at the string-substitution section for `${CLAUDE_EFFORT}`; `setup` and the README read where plugin option values are stored from the live sections instead of restating it.

### Fixed

- **`/bugs:write` no longer says where `/bug` sends a report.** Where it goes now depends on how the person is connected, so the boundary and its record point at the live `/bug` row. The skill still offers `/bug` only for defects in Claude Code itself and never runs it.
- **`/bugs:write` no longer says the Bash tool returns a command's complete output.** The decision, put the bound in the pipe, stays; how much output reaches the result is read at the tools reference's output limits section.

## [0.11.17] - 2026-10-11

### Changed

- scan: gates now receive the role map's verifier effort as the Agent tool's per-spawn `effort`, and never run at a lower effort than the hunters; hunters still run at the session level. The report and README name each stage's effort as well as its model. With no role map both stages run at the session level.

## [0.11.16] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.11.15] - 2026-10-04

### Changed

- **`/bugs:write` names its successors ([#6279](https://github.com/melodic-software/claude-code-plugins/issues/6279)).** A new `## Next` section routes a report ready to file to `/work-items:track add`, an undiagnosed defect to `/debugging:debug`, and one whose root cause is known to `/implementation:implement`. The Step 5 "A fix is next" hand-off names the same two skills when their plugins are installed and keeps a generic fallback otherwise.

## [0.11.14] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.11.13] - 2026-10-03

### Changed

- `scan` takes each stage's model from the multi-agent role map (`/multi-agent:route`): hunters use the `retrieval` role, gates the `verifier` role, through the `single` variant for a one-agent stage and the `fanout` variant otherwise, and a gate never runs on a weaker model than the hunters. Without the multi-agent plugin both stages inherit the session model, or run on `opus` under a frontier or unknown session, and the report says once that enabling multi-agent makes routing configurable. The skill no longer reads the loop-lane capability tiers.

## [0.11.12] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The `scan` and `write` skill descriptions no longer contain angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.11.11] - 2026-10-02

### Changed

- `write` Step 3 accepts a pasted screenshot or image path as evidence for Expected vs actual, names it under Notes so it is attached when filed, and asks for still frames instead of a video file. A repo that wants a screenshot on every rendered-output report says so in its `.claude/bugs.md` Gotchas section.

## [0.11.10] - 2026-10-02

### Changed

- The `output_dir` option title reads "Output directory", the title every plugin uses for that key
  under the plugin option naming convention (`docs/conventions/plugin-option-naming/`).

## [0.11.9] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.11.8] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.11.7] - 2026-09-30

### Fixed

- **`scan` context links read as the relative paths they point to.** The link text in `findings-report.md` and `lenses.md` no longer carries the literal plugin-root token, which is not substituted in a context file.

## [0.11.6] - 2026-09-30

### Changed

- **The `/bug` Boundary bullet in `write` no longer asserts that the command ships with Claude
  Code.** It keeps the provenance class, what the command does and how it is invoked, in the
  native-references template form.

## [0.11.5] - 2026-09-29

### Added

- **`write` carries a Boundary section for the built-in command `/bug`.** `/bug` reports a
  defect in Claude Code itself to Anthropic; this skill reports one in the person's own code. The
  model offers the person-run command when the defect is in Claude Code.

## [0.11.4] - 2026-09-29

### Changed

- The README Configuration section states the promotion path for consumer `## Gotchas`: repo-specific
  lines stay in the layer, and a line that is not repo-specific is filed as an issue on this
  marketplace for curation into the shipped skill (#3547).

## [0.11.3] - 2026-09-28

### Added

- **`scan` and `write` concatenate consumer `## Gotchas` from the `.claude/bugs.md` cascade** ([#3547](https://github.com/melodic-software/claude-code-plugins/issues/3547)). `scripts/concat-gotchas.sh` reads user-global, team, and local overlay layers in order and injects the combined section at skill load. Missing layers are absent, not an error. A fenced block inside a consumer section is kept whole, and a heading inside a fence does not end the section. Consumer lines follow the same failure-driven rule as bundled ones. Per config-cascade 1.3, a project root that is home (or an ancestor of it) or outside a git work tree reads user-global only (paths compared after folding slashes, a trailing slash, and case), and a layer path naming the user-global file is not read twice. Bundled gotchas stay in each skill body; consumer lines append after them.

## [0.11.2] - 2026-09-28

### Changed

- `reference/config.md` records that a `## Gotchas` section outside the YAML fence is the local
  cascade tier for `/bugs:scan` and `/bugs:write` (#3547).

## [0.11.1] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.11.0] - 2026-09-23

### Changed

- `scan`'s report opens with a `**Needs you**:` line naming each finding that waits on an operator
  decision or route choice, omitted when nothing waits.

## [0.10.5] - 2026-09-22

### Changed

- `scan` applies the bare `needs-triage` floor when it files an issue.

## [0.10.4] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.10.3]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.10.2]

### Changed

- **`scan`, `setup`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.10.1]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Seven surfaces were rewritten: this changelog, `reference/config.md`, the three `skills/scan/context/` documents, `skills/write/context/template.md`, and the `pagination-correct-offset` eval fixture. Wording only, with no change to any lens, severity rubric, gate rule, or config key. Twelve headings changed anchor; nothing in the repository linked to any of them. The `reference/config.md` H1 moved to the colon form its four sibling plugins already use, so this copy converges rather than diverges. The released sections corrected in place are 0.9.0, 0.8.0, 0.7.3, 0.7.2, 0.7.0, and 0.5.2: their wording changed, their facts did not.
- **The changelog names the plugin instead of calling it a seam.** It now reads "through the `work-items` plugin", which is the concrete thing a reader goes looking for.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, `reference/config.md`, every `skills/*/SKILL.md`, and the `skills/*/context/` tree. One fenced template line in `skills/write/context/template.md` keeps its dash, because two expectations in `skills/write/evals/evals.json` pin that string and the fence already exempts it.

## [0.10.0]

### Added

- **`scan`:** a sizing rule. Hunters dispatch on the fast tier and gates on the strong tier through
  the Agent tool's per-invocation `model` parameter; the body names the fleet's ordered capability
  tiers and resolves the current alias from the loop-lane convention's dated binding rather than
  restating one of its own.
  The scope class (small, medium, large, from the enumerated file and line counts) picks the lens
  count and the gate cap per wave, and `${CLAUDE_EFFORT}` stays the ceiling on lenses and refill
  waves. The gate's stance does not change with any of it.
- **`scan`:** a main-thread triage step between the hunters and the gate that seeds from the prior
  report's "Candidates not gated" rows on a rotation or named-lane run, merges same-cause
  candidates, parks cosmetic-impact ones as side observations, and cuts to the cap, so no gate is
  spent on a duplicate and a cut candidate is gated on the next pass over its lane instead of
  re-derived.
- **`scan`:** a filing ladder in the hand-off step. An interactive run routes a local finding (one
  plugin, no documented contract change, a test file to extend) to the implement lane in the same
  session; a non-local or security-relevant finding, and every finding from an unattended run, is
  filed. `--track` applies the same ladder. The scan itself still edits nothing.
- **`scan`:** hunters may follow one hop outside the scope and tag the candidate `out-of-lane`; the
  report and cursor carry the tag.
- **`scan`:** the report gains a run-metadata paragraph, a "Candidates not gated" tail, and a "Side
  observations" section; the cursor block gains `scope-class`, `scope-list`, `not-gated`, and
  `out-of-lane` keys. Existing keys keep their meaning.

### Changed

- **`scan`:** rung 1 of the cursor ladder requires an exact match on the provenance line; a fuzzy or
  semantic search prints why and falls through to rung 2.
- **`scan`:** scope enumeration drops test suites, which hunters read for a unit's contract and never
  hunt; the persistence step writes the report with the Write tool; and the verb contract says a
  cloud or scheduled run passes `--track`, because the filed item is the only output that outlives
  the container.

## [0.9.13]

### Changed

- **write:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.9.12]

### Added

- **`scan`:** a Budget subsection that reads the caller's effort level through the
  `${CLAUDE_EFFORT}` substitution and scales the recall stage by it. `low` dispatches one lens with
  no refill wave and stops at the first verified finding, `medium` dispatches two with one refill
  wave, and `high` and above keep the existing four-lens budget, so behavior at the default level is
  unchanged. The verification gate, the 10-candidate wave cap, and the "if uncertain, it is NOT a
  finding" rule are explicitly outside the scaling. A run names its effort level and lens count in
  the report metadata so a narrowed sample does not read as a clean lane, and a body read directly
  rather than skill-loaded falls back to the full budget.

## [0.9.11]

### Changed

- **`write`:** the report is read by a person, so the emit step points at `/writing:be-concise`,
  presence-gated with a stated fallback. The five-field structure is unchanged.

## [0.9.10]

### Changed

- **`write`:** corrected the stale `/bugs` self-name to `/bugs:write`; dropped the body's
  "Trigger conditions" section, which restated the description; consolidated the description's eight
  trigger phrases into the two intents they cover; lowered the caps emphasis on six ordinary
  instructions; removed a duplicate boundary bullet; deleted the worked example and the
  "Negative-constraint reminders" list from `context/template.md`; and routed Step 5 and both
  template footers through `/work-items:track add` when that plugin is installed, with the `gh`
  path as the fallback.
- **`scan`:** folded the git-hotspot lens into Step 1 as a hotspot reading order handed to every
  hunter, leaving four lenses; pointed the findings-report severity-rubric reference at the section
  that holds it; stated the verification gate's read-and-falsify requirement at normal volume; and
  dropped the "V1" version markers from the cursor and budget rules.
- **README:** filing a report now names the `/work-items:track add` hand-off alongside the `gh` path,
  so the README and the skill agree.

Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.9.9]

### Fixed

- **`scan`, `write`:** the git pre-compute lines moved out of `## Pre-computed context` into a
  "Repository context. Gather first" body section of individual Bash calls, one command per call,
  each `head` bound kept inside its command and a failure read as an unknown value. The harness
  composes a skill's whole pre-compute block into one shell invocation, and a worktree-isolated
  session refuses a git-bearing compound command, which blocked these skills from loading inside a
  worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where
  they were.

## [0.9.8]

### Changed

- **`setup`:** spell the argument hint `check | apply` to match sibling
  setup skills (#3542).

## [0.9.7]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.9.6]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.9.5]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.9.4]

### Changed

- **`scan`'s `## Cross-references` becomes a `Reference index. Load on demand` table**, each row
  keyed to the pipeline step that sends you to that spoke. `write`'s `context/template.md` pointer
  now says when to read it. Both were blind pointers: they named what each file held and never when
  to open it. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.9.3]

### Changed

- **The generated options block sits under `## Configuration`.** It was under `## Install`, where a
  reader looking for the plugin's options would not find it. The generated table itself is
  unchanged; only its placement moved. Docs-hygiene sweep, L8-write-for-humans.

## [0.9.2]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.9.1]

### Changed

- **Instruction-surface de-slop (#2891, bugs cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.9.0]

### Changed

- **BREAKING: the plugin is renamed `bug-report` → `bugs`.** With `scan` beside `write`, the plugin's
  identity is the full front half of the bug lifecycle: find them, report them. The old name
  described only the second half. Skills are now `/bugs:scan`, `/bugs:write`, `/bugs:setup`; the
  tracked team config surface renames with it (`.claude/bug-report.md` → `.claude/bugs.md`, same keys,
  same cascade, per `reference/config.md`); the plugin-data root moves with the plugin name, so
  previously persisted reports and cursor metadata are not read by the renamed plugin (re-created on
  the next run). No aliasing or migration shim is shipped. Migration: the two names are distinct
  plugin installations, so install `bugs@<marketplace>` (declare + enable + install), then disable
  and uninstall `bug-report@<marketplace>`; and rename every configured cascade layer, not just the
  team file: `~/.claude/bug-report.md` → `~/.claude/bugs.md`, `.claude/bug-report.md` →
  `.claude/bugs.md`, and `.claude/bug-report.local.md` → `.claude/bugs.local.md`, keeping the
  overlay gitignored. Historical entries below retain the old name.
  The persisted report frontmatter keeps `type: bug-report` unchanged. Storage-format identifiers
  stay stable across renames (ADR 0013).

## [0.8.0]

### Added

- **`scan`: proactive bug hunting over resting code.** A third skill,
  `/bug-report:scan`, that looks for defects **nobody has observed yet**: no diff, no failing test,
  no stack trace, no comment marker required. One invocation is one bounded pass: hunt a target
  (`/bug-report:scan <path|feature|diff>`) or, bare, the next lane in a rotation, then stop. Findings
  come out in this plugin's existing five-field shape, each labeled `reproduced` or
  `verified-by-reading`.
- **Recall and precision are separated into two stages.** Per-lens hunter subagents are told to be
  generous; a **separate fresh-context verification gate** is told to refute, and only candidates
  that survive it reach the report. The agent that discovers a candidate never grades it, refuted
  candidates are retained in the report with their refuting argument rather than silently dropped,
  and refill waves after a fully refuted wave are capped. Five V1 lenses ship in
  `skills/scan/context/lenses.md`: contract-vs-body mismatch, boundary and edge cases, cross-file
  consistency drift, state and concurrency hazards, and git-hotspot-guided reads.
- **Bare invocation is read-only toward the repository; filing needs `--track`.** A bare run never
  edits, branches, pushes, or files. `--track` files verified findings through the `work-items` plugin
  as **raw intake**: duplicate search first, `needs-triage` resolved from the consumer's live label
  set across both label axes, no label creation, and a body provenance line the lane cursor later
  reads. It degrades to report-only with a printed notice when no tracker resolves. `--dry-run`
  persists nothing and advances nothing.
- **Rotation state is derived statelessly, never from `.work/`.** Bare runs pick their lane down a
  three-rung ladder: tracker filing history, then the newest report carrying a valid rotation cursor
  block, resolved through the same directory precedence persistence uses, then a deterministic
  date-derived floor. A fresh clone therefore rotates
  correctly with zero stored state. The run reports which rung it used. Per-run budget: stop at 3
  verified findings or a complete lane sample, at most 10 candidates per wave, at most 2 refill
  waves. A lane sample being complete is never reported as the lane being bug-free.
- **`reference/config.md`: the single home for the `.claude/bug-report.md` key contract.** Layers
  and resolution order, per-key merge semantics declared beside the keys they govern (`lanes`
  concatenate with an explicit empty-list opt-out; `filing_posture` is a nearest-wins scalar), the
  file format, and the key partition rule that keeps `output_dir` a native `userConfig` value and out
  of the cascade file. Both `scan` and `setup` cite it; neither restates it.

### Changed

- **`setup` is no longer check-only: it is now `check | apply`.** The plugin gained a second
  configuration surface: the tracked, cascade-layered `.claude/bug-report.md` that `scan` reads for
  its lanes and filing posture. That surface dissolves the check-only carve-out 0.5.0 adopted. `check`
  still inspects both surfaces read-only; `apply` writes or updates that one tracked file and
  nothing else, drafting lane candidates from the repository, confirming them one decision at a
  time, updating conservatively rather than overwriting, and verifying against the file on disk
  afterward. `output_dir` is unchanged: it stays a personal `userConfig` value that Claude Code's
  own configuration prompt owns, and this skill still never writes it.
- **Convention registries record the new surfaces.** The config-cascade convention gains a
  `bug-report` implementers row, and the plugin-data report-keying row now covers `scan` as a
  slug-keyed producer of findings reports and cursor metadata alongside `write`'s `--file` reports.

## [0.7.4]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.7.3]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). This skill is
  check-only, with no `apply` action, and `check` still closes by telling the reader to
  rerun it in a fresh session and report the observed value, never asserting an unobserved
  change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.7.2]

### Changed

- **`setup`: the "write a report instead" boundary names the Skill tool (#3002).** "use
  `/bug-report:write`" became "invoke `/bug-report:write` via the Skill tool". Wording only. The
  boundary itself is unchanged. Follows the invocation-mode rubric's cross-skill phrasing rule,
  now unconditional after the fleet sweep.

## [0.7.1]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.7.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.6.0]

### Changed

- **Filed reports carry the native GitHub Issue Type (`#552` member 1).** All three filing sites
  (the write skill's hand-off step, the README filing section, and both report-footer templates) now
  pass `--type Bug` on `gh issue create`, with the org-only caveat: native Issue Types are an
  org-repo feature, so on personal / non-org repos the flag is dropped and a `type: bug` label is
  added instead when the repo defines one. Previously filed issues carried no type axis at all.

## [0.5.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.5.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.5.0]

### Changed

- **Setup adopts the uniform contract's check-only carve-out** (fleet
  conformance wave, dim 8). The plugin's entire configuration is the native
  `output_dir` userConfig, so `check` is the sole action: it verifies and
  reports, states the machine-private-vs-repository tradeoff instead of
  asking, and routes reconfiguration through Claude Code's native flow with
  the fresh-install-only `--config` semantics stated. Rechecks after
  reconfiguration defer to a fresh session (the rendered value is injected at
  load).

## [0.4.0]

### Changed

- Renamed the `bug-report` skill → `write`. Update any `/bug-report:bug-report` invocations to
  `/bug-report:write`; the plugin ID (`bug-report`) is unchanged, only the skill's leaf name moved.
