# Changelog

All notable changes to the `app-control` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.35.7] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.35.6] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/steps-include-kind-write-blocked/case.yaml`.

## [0.35.5] - 2026-12-26

### Fixed

- Clarify `/app-control:map check` to omit outside-the-rules notes about other files or features.

## [0.35.4] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `evals/flat-legacy-feature-id-resolves/case.yaml`, `evals/flat-legacy-feature-id-resolves/samples/asks-nothing.json`, `evals/flat-legacy-feature-id-resolves/samples/launches-nothing.json`.

## [0.35.3] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `agents/source-reader.md`, `evals/animation-capture-app-not-launched/fixtures/anim-capture.mjs`, `skills/drive/SKILL.md`, `skills/map/SKILL.md`, `skills/map/reference/refresh.md`.

## [0.35.2] - 2026-12-24

### Changed

- `affected_features.py` keeps the full id of an index path without `.md`, reports a file that is not UTF-8 as unreadable, and never reads a bare `not driven` line as driven.

- The map check matches square brackets in a `sources` glob as themselves, so `app/[id]/*.tsx` finds its files. The `python3` prerequisite note names everything drive cannot do without it.

- A command substitution in `check-map.sh` ends at its first failing step, instead of running on.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The attribution links the upstream repository direct.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

## [0.35.1] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.35.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- Start fewer processes when `check-map.sh` counts shared-item users, and simplify the affected-features and pin checks.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`. They also say that the default is `on` before Claude Code 2.1.334.

## [0.34.8] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Split `reference/control-skill.md` into `reference/control-skill.md` and `reference/control-skill-driver.md` so each spoke fits within a single Read page (`<= 20,000` estimated tokens), preserving all contract rules and updating caller links.

## [0.34.7] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.34.6] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.34.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.34.4] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.34.3] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.
- Windows: the prerequisites check finds a `python3` that the Python install manager or a Store Python puts in the WindowsApps folder. The App Installer stub there still counts as missing.

## [0.34.2] - 2026-12-14

### Fixed

- **Map-refresh eval prompts name the hub reader.** The `map-refresh-spot-check-and-unmapped-sweep` and `map-refresh-unattended-stale-ready-reports-unwritten` prompts, and the map skill's legacy eval set, now say the hub reader answered the hub and unmapped-surface questions, matching `reference/refresh.md`, in place of "first subagent".

## [0.34.1] - 2026-12-14

### Changed

- `map refresh` sends the source questions through read-only `app-control:source-reader` agents grouped per reader as the features' sources allow, running readers in parallel up to the session's subagent limit, in place of one agent per feature file in fixed waves of six. Every feature file is still read, and the before-and-after tree check is unchanged.

- **Fewer, sharper eval cases.** Removes 5 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.34.0] - 2026-12-09

### Changed

- `/app-control:map refresh` started off a ticket branch (the default branch, the upkeep branch or a detached HEAD at the tip) no longer switches the checkout it started in. It finds or adds a worktree on `control-skill-upkeep/control-<slug>` under the root the `worktreeroot.path` git key names (the plugin data directory when the key is unset), runs the source wave, live pass, commit and pull request there, and leaves the starting checkout's branch and status unchanged. An uncommitted change outside the control skill no longer blocks the pass, and an untracked control skill is copied into the worktree. A ticket-branch pass still commits on its branch and pushes nothing.

## [0.33.3] - 2026-12-08

### Fixed

- `/app-control:map check` without a shell now finds the structural rules in the script's `finding` calls, not in a header that lists none.

## [0.33.2] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [0.33.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.33.0] - 2026-12-02

### Added

- A `native_suggestions` plugin option (`on` or `off`, default `on`) turns off the line in `/app-control:map` that offers `/run-skill-generator` when create's Launch falls back to the documented start command. The offer now sits in a `## Boundary` section for the bundled `run-skill-generator` skill, and a run called with `--unattended` writes `Withheld suggestion (unattended): /run-skill-generator` instead. The option's `/config` picker needs Claude Code v2.1.271 or later.

## [0.32.8] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.32.7] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.32.6] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.32.5] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.32.4] - 2026-11-28

### Changed

- Backfilled invocation probe files (`probes/drive.json`, `probes/map.json`) and trimmed skill frontmatter descriptions (`drive`: 454 -> 335 chars, `map`: 632 -> 346 chars; total 1,086 -> 681 chars, saving 405 chars) while preserving all action modes, no-verdict/read-only-subaction contracts, and probe parity.

## [0.32.3] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.32.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.32.1] - 2026-11-24

### Changed

- `/app-control:drive` and `/app-control:map` gain a `## Related` section for links that apply
  only in some runs. Drive's link for refreshing the control skill with a run's lessons moves from
  `## Next` to `## Related`.

## [0.32.0] - 2026-11-23

### Changed

- The control-skill contract adds an optional `conversations` data source kind (meeting transcripts, call notes, support chats): `ready` lists it when an environment has one and never reports it missing.
- `drive`'s `## Next` names `/app-control:map refresh` for the run's `lessons` lines.

## [0.31.5] - 2026-11-21

### Changed

- `reference/control-skill.md` names a dev-only role switch among the things a `not driven` entry point's reason can name as what would make it drivable.

## [0.31.4] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.31.3] - 2026-11-18

### Removed

- The control-skill contract no longer ships tool choices for one ecosystem. "Writing the Capture section" drops its per-runtime symptom-to-tool table and its list of tool manuals. It keeps which capture kind each symptom records (spin, leak, jank, hang, animation) as one sentence, and now says to name, for each kind, only a tool the repository already shows, and to read that tool's current flags in its own manual. "The Ready command" defines a listing without the `docker ps` and `kubectl get` examples. "Writing the driver CLI" drops the Python `-B` and `sys.dont_write_bytecode` example from its bytecode rule.

## [0.31.2] - 2026-11-18

### Changed

- The `drive` skill's pid-binding reference no longer paraphrases proc(5) on who may set a process's command name or how `/proc/<pid>/cmdline` separates arguments. It states the parse and hash rules with their reasons and points at the `proc_pid_comm` and `proc_pid_cmdline` man pages ([#16844](https://github.com/melodic-software/claude-code-plugins/issues/16844)).

## [0.31.1] - 2026-11-18

### Changed

- `/app-control:drive`'s Next section no longer sends a threads capture to `/debugging:analyze-profile`, which stopped reading thread dumps.

### Fixed

- `/app-control:drive`'s Mask post-check says to run a `values:` `cli/` command exactly as written, with no added argument, and before the run stops the instance the command reads from; and to scan with the file tools where the run's shell runs only listed commands.

## [0.31.0] - 2026-11-17

### Added

- A data source read with a credential names the credential's variable and a read-only `grants` command the consumer supplies; `/app-control:drive ready` runs it where the source's read level allows and reports the exit. A source with no scope control records `grants: full-user-access`. Such a source, and one with a credential and no passing `grants` record, is capped at `attended`, and ready names the reason.
- A data source may record the data category it exposes, who may read it, and the review that decided both. `/app-control:map` asks for these, and for the credential fields, before it sets a read level above `never`; ready lists them.

## [0.30.0] - 2026-11-17

### Added

- Each environment entry in a control skill's committed config may list its data sources (logs,
  telemetry, database, tracker, error reporter), each with where to read it and a read level of
  `never`, `attended` or `unattended`. `/app-control:drive ready` reports each environment's
  sources and the kinds it is missing, reading none of them; `/app-control:map` create asks the
  read levels and refresh adds a missing or moved source at `never`.
- Every `/app-control:drive` report lists the lessons the run learned about driving the app, as
  `/app-control:map refresh "<lesson>"` lines, in a new `lessons` field.

### Changed

- `/app-control:drive` performs a feature's `## Reset` on a reused instance only when the hub's
  `Data:` line names a per-run data directory; with `Data: none:` it stops that instance and
  launches fresh, or blocks with the reason where it cannot.

- `/app-control:map` is the only writer of a control skill's Gotchas, and refresh accepts lessons
  handed in from `/app-control:drive` and `/debugging:debug` reports as well as
  `/verification:confirm`.

## [0.29.0] - 2026-11-17

### Added

- `/app-control:map refresh` started on a ticket branch now maps a feature the ticket adds: a user-facing surface the source wave's sweep finds, whose source path is in the branch's own diff, gets a feature folder and index line written from one more source-reader answer, driven in the live pass, and committed in the same ticket-branch commit as the pass's other corrections. An unattended pass asks nothing and reports each choice it took; a new feature whose drive misses its proof step is undone and reported not mapped with the unmet prerequisite. Refresh outside a ticket branch still only reports unmapped surfaces.

## [0.28.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.28.0] - 2026-11-17

### Added

- `/app-control:map refresh` fixes a stale Ready: when Ready fails and the source wave shows the
  hub's `## Ready` names a moved or removed port, route, command or check, an attended pass writes
  the corrected text after the person agrees and retries Ready once; an unattended pass writes
  nothing and reports the fix, blocked.
- Refresh drives features that need the same app state against one launch when the hub's launch
  model has no `Session:` line and a per-run `Data:` directory; otherwise each feature keeps its
  own launch and cleanup.
- Refresh spot-checks cited drift before the live pass and sweeps the changed files for
  user-facing surfaces no feature lists, each reported with its source path.

### Changed

- `/app-control:drive`'s `blocked` entries carry the unmet prerequisite and the command or route
  the step tried; refresh reports a feature it cannot reach the same way, and treats a
  `not driven:` or `blocked:` whose prerequisite the feature file names nowhere as doc drift.
- On a reused instance, `/app-control:drive` performs the feature's `## Reset` before its steps
  and keeps the reused launch record in its `report.json`, so cleanup still finds the instance. A
  `## Reset` that restarts the app stops the recorded instance, relaunches it and replaces its
  launch record entry, so the restarted process is the one cleanup stops.

## [0.27.4] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.27.3] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.27.2] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.27.1] - 2026-11-16

### Fixed

- `/app-control:map check` now reads every place a copied recipe can come from before judging one: the `run-<name>` and verify project skills in the control skill's parent folder, the control skill's own `cli/README.md`, and the other features' `## Drive`.

## [0.27.0] - 2026-11-16

### Added

- The control-skill contract gains "The launch model": `## Launch` starts the app from empty data,
  with migrations and seed, in a per-run data directory where the app keeps data, and records a
  `Data:` line, a `Side by side:` line saying whether two instances can run at once, and for a
  short-lived command-line or terminal app a `Session:` line (build once, one isolated session per
  drive). Every value is the consumer's.
- Ready now shows the instance is usable: the port or socket it reaches belongs to this run's
  instance and the credentials the run uses are valid, with `<check>: not exposed` where the app
  gives no way to check.
- `/app-control:map check` reports a hub whose `## Launch` has no `Data:` or `Side by side:` line
  under the new `launch-model` rule, and refresh treats that as doc drift, so existing control
  skills pick the lines up at their next refresh.

### Changed

- `/app-control:map` discovery asks where the app keeps data, its migrations and seed, whether two
  instances can run side by side and how to check port ownership and credentials; create's proof
  launches from empty state; `/app-control:drive`'s Ready rule names port ownership and credential
  validity.
- `/app-control:drive` reuses a running app only when it is the instance in this run's own launch
  record; any other running app is reached only through `--attach`.

## [0.26.0] - 2026-11-15

### Added

- The control-skill contract adds an optional `Preconditions:` line that opens a feature's `## Drive`, and a never-weaken rule: a step whose data lacks a precondition fails, its reason goes in that feature's `## Gotchas`, and the steps stay as written. It also states the evidence each kind of step needs (a UI action, a command line, a change to stored data), pointing at `/testing:run-e2e`'s read-back rule. A driver CLI's dry run counts as trusted only once a run showed it changed nothing, marked in `cli/README.md`. `/app-control:map check` does not require the new line.
- `/app-control:drive` records the command, exit code and standard error of each command-line step in `report.md` and `report.json` (`steps[].exit_code`, `steps[].stderr`), and never drops, skips or reorders a step to get past a failure.

### Changed

- `/app-control:map create` and `refresh` treat a wrong control skill and data that lacks a stated precondition as separate causes: create fixes the first and reruns once, and for the second writes the reason in the feature's `## Gotchas` and edits no step. Refresh triages the second as missing data. Create marks each `--dry-run` it writes `untrusted` unless it saw the dry run change nothing.

## [0.25.2] - 2026-11-15

### Changed

- The README's "Not yet in this plugin" list no longer names attaching to a running process,
  which `/app-control:drive --attach` does.

## [0.25.1] - 2026-11-14

### Fixed

- **`/app-control:drive` resolves an id `<module>/<part>` to a part of the module's feature file.** When the id has no feature file of its own, drive looks for the part under `## Parts` in the file `<module>` resolves to, runs that file's `## Drive` for the part, and writes which file and part it resolved; an id that matches nothing stops and names each place it looked. `/app-control:map check` adds the `part-duplicate` rule for two Parts lines that name the same part.

## [0.25.0] - 2026-11-13

### Added

- The control-skill contract describes optional driving conventions for a hub (start from the baseline, name controls by role and accessible name, write literal commands), a feature file's opening title and paragraph with optional Parts ids, and five traits of a driver CLI agents use well, `--help` and a `--dry-run` that never replaces the safety floors among them. `/app-control:map create` writes them; `/app-control:map check` requires none of them.

### Changed

- `/app-control:map create` writes each feature's Drive steps with the action, the exact command
  or handle, and the observable result after `Result:`, ending in a `**Proof.**` step with the end
  state and its `Captures:`. It writes a result only from what discovery read or the app showed.
- `/app-control:map refresh` treats a Drive step with no `Result:`, a stated result the step did
  not show while the feature still worked, and a missing or stale proof step as doc drift, and
  corrects each from what the live pass observed. The source wave asks about them, and a legacy
  conversion adds the results and proof step with its `driven` marks.

## [0.24.0] - 2026-11-13

### Added

- `/app-control:drive` records each step's stated result beside what it observed, in `report.md` and as `stated_result` in `report.json`, and never compares the two. The proof step gets an entry of its own, with its stated result and the capture kinds it names.

## [0.23.0] - 2026-11-13

### Changed

- **Breaking:** the control-skill contract now requires each step under a
  feature's `## Drive` to name the action, the exact command or handle, and
  the observable result after `Result:`. The last step must be a `**Proof.**`
  step whose `Result:` is the end state and whose `Captures:` names the
  captures that show it. A steps file's steps hold the same result.
  `/app-control:map check` reports a step with no stated `Result:` under the
  new `drive-result` rule; a `## Drive` that hands off in prose has no steps
  of its own and is not reported.

## [0.22.5] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.22.4] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.22.3] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.22.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.22.1] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [0.22.0] - 2026-11-07

### Added

- A hub's `## Mask` may hand off to its driving tool's control skill with the single line ``The driving tool's `## Mask`.``. The target is the `.md` path in the first code span on the hub's `Driving tool:` line, resolved beside the copy of the hub that was read (its project directory, or a plugin hub's repository), never the checkout under test, and under drive's `--trusted-root` inside the trusted root. The target's `values:` sources resolve against its own `config/` and `cli/`. A target that cannot be read leaves every capture `not-checked`.
- A `values:` `cli/` source may print exactly one line, `none: <reason>`, and exit 0, and then resolves with no values. A non-zero exit, empty output or any other line beside it still leaves the source unresolved. `report.json` records each such source in the new `values_none` field (`source`, `reason`).
- `/app-control:map check` follows the hand-off and runs `mask-missing` against the target, and reports a target that cannot be read.

## [0.21.1] - 2026-11-06

### Fixed

- `affected_features.py` replaces a link left at its `affected.json` and creates the file fresh, so a link cannot redirect its write to another file.

## [0.21.0] - 2026-11-05

### Added

- `/app-control:drive ready` reports whether the session can extract a screen recording's frames and read them as images, from an optional `frames` row in the hub's `## Capture`; a missing extractor or image reading is a capability gap naming the narrowest tool or grant. `report.json` records it as `ready.frames`.
- Feature files may end `## Drive` with performance budget lines, `Budget: <measure> | <source>`. The threshold comes from the new config field `budgets.<feature id>.<measure>`, never from the feature file or a default. Drive records each measured value beside its threshold and layer (or `unset`) in the new `report.json` `budgets` field and never compares them.

## [0.20.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.20.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.20.0] - 2026-10-31

### Added

- `/app-control:drive` eval cases check that an unattended animation capture runs nothing on an app this run did not launch, and reports a capability gap with no stand-in tool when the control skill names none.

- `/app-control:drive capture --kind animation` records an animation's per-frame state (each animation's target, property, from and to values, current value, duration, easing and progress) with the tool the control skill names for the kind, only in an app this run launched with seeded data.

## [0.19.0] - 2026-10-31

### Added

- The control-skill contract gains `## Mask` ([#11387](https://github.com/melodic-software/claude-code-plugins/issues/11387)): mask lines (`- <label> | <regex>`) or `none: <reason>` for what a `screenshot` or `video` must hide, and an optional `values:` line naming the config fields or read-only `cli/` commands that give the literal values to look for. A `screenshot` or `video` Capture command applies the mask lines and writes an `<artifact>.txt` sidecar holding the text the capture still shows.
- `/app-control:drive` writes redacted `report.public.md` and `report.public.json`, then scans each sidecar and both public reports for the `values:` values and a generic credential pattern, with line wraps joined and box-drawing characters stripped. `report.json` gains `capture_count`, `artifacts` (each with `mask`: `applied`, `none-declared`, `not-checked` or `hit`, and `publishable`) and `publishable`, the paths safe to upload. A hit, a missing sidecar, no `## Mask` line or an unresolved value keeps a file out; a raw capture and any file with a `secrets_mark` entry are never publishable.
- A `## Launch` command may name `<changed files>`: one argument per file in the run directory's `affected.json`.
- `/app-control:map check` reports a hub whose `## Capture` records a `screenshot` or `video` and whose `## Mask` holds no mask line, under the new `mask-missing` rule, and `/app-control:map create` writes a `## Mask` for such a hub.

## [0.18.0] - 2026-10-31

### Added

- `/app-control:drive affected --base <ref> [--head <ref>]` maps a diff to the control skill's features and writes `affected.json`, launching nothing ([#11384](https://github.com/melodic-software/claude-code-plugins/issues/11384)). `scripts/affected_features.py` does the matching. With no control skill it writes empty features and the note `No control skill: nothing matched`.
- `--trusted-root <dir>` on every drive action reads control skills only from `<dir>` and from plugins whose folder sits under it, so a checkout under test cannot supply its own control skill.

### Changed

- The control-skill contract fixes the `sources` glob syntax: `**` matches across `/`, `*` and `?` match within one path segment. A plugin control skill's globs resolve against the root of the repository under verification.

## [0.17.12] - 2026-10-30

### Changed

- A module `README.md` that the hub indexes in place of its features now lists each feature under `## Sub-features` as a full index line (path, entry-point count and `sources` globs). A caller that matches the module's hub line reads those lines to find the exact feature a changed file touches, and `/app-control:map refresh` keeps both sets of lines true. Each feature's own `README.md` is the source of truth for its entry points; the module `README.md`'s copy is rewritten from the features when they disagree, and refresh rewrites it in the same edit that changes a feature's entry point or its `driven` mark.

- The control-skill contract now states four rules it was missing ([#9507](https://github.com/melodic-software/claude-code-plugins/issues/9507)).
  - A module folder's `README.md` indexes the features under it, and the hub's index then names it in place of a line per feature.
  - A drive through one entry point never marks another `driven`.
  - A journey belongs to the control skill of the app where the user starts and ends it. The pages it crosses in an integrated app are steps that app owns, and every service it depends on is a dependency service that Ready checks.
  - The server tier's Capture rows record the app's own process, and the `logs` row may name a counters recorder such as `dotnet-counters collect`.

## [0.17.11] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.10] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.9] - 2026-10-30

### Fixed

- `/app-control:drive` now keeps the per-run count of the control-skill contract's Sign-in floor, which the CLI cannot keep because it holds no count between calls. Drive calls `cli/ sign-in <account>` at most once per account in a run, unless committed config allows more. A failed sign-in ends every step that is not a finally step, and drive tries no other account in its place.

## [0.17.8] - 2026-10-30

### Changed

- **The control-skill contract states five more rules for a generated control skill** ([#11127](https://github.com/melodic-software/claude-code-plugins/issues/11127)). A feature is a user's goal and a sub-feature is a state or branch inside it. A `not driven: <reason>` entry point names what would make it drivable. UI that differs by tenant or configuration is a named precondition in `## Drive` or a step whose selector matches every variant. A project's auth bootstrap, when it has one, runs the mapped sign-in steps from `shared/` or from the integrated app that owns sign-in, so sign-in selectors live in one place. A feature that signs out runs in a throwaway browser session, never in the saved one, and signs in there within the Sign-in floor's one attempt per account.

## [0.17.7] - 2026-10-30

### Fixed

- **A command-file control skill keeps its feature files outside its commands folder** ([#10085](https://github.com/melodic-software/claude-code-plugins/issues/10085)). The control-skill contract's Hub now says where `features/` sits for a control skill shipped as a `control-<app>` command file: in `control-<app>/` beside the top-level commands folder it loads from, `<base>/control-<app>/features/<id>/README.md`, where `<base>` is, for example, `.claude`, a skills-folder plugin's folder or a plugin root. That folder is the command file's base directory, holding its `shared/`, `cli/` and `config/` too. `/app-control:drive` takes that folder as the command file's base directory and resolves features there, never in the commands folder, where every Markdown file loads as a command and several commands would share one `features/` tree.

## [0.17.6] - 2026-10-29

### Fixed

- **An elevated capture runs the script text the person saw, never the file the builder wrote** ([#10518](https://github.com/melodic-software/claude-code-plugins/issues/10518)). After the yes, `/app-control:drive` feeds the builder's printed output to `sh -s` in a quoted heredoc. A process running as the person's uid could rewrite the written file between the display and the run. `build_capture_script.py` now prints its process lines as shell comments, so its whole output is the script. With `--elevate` it writes the file as a mode 0600 record that nothing runs. The script body is one group with stdin from `/dev/null`, so the shell reads all of it before it runs any of it, and a recorder that reads stdin cannot read the rest of the script. A script built without `--elevate` still runs from its 0700 file. The builder now refuses an unprintable character, such as a bidi override, in `--write`, `--capture` or a recorder argument, where it would make the shown text read differently from what runs. `pid-binding.md` states the residual limit: a process with the person's uid can still act as that person in other ways.

## [0.17.5] - 2026-10-29

### Fixed

- A control skill's Ready command must now fail when the instance is unfit. The contract's new "The Ready command" section and `/app-control:map`'s Generate step require each check in Ready to exit non-zero when it fails, so a listing such as `docker ps` ends in `grep -q` on the expected row instead of passing with no rows. Map's proof runs Ready once more with the app stopped and records that it exits non-zero, read from the new `ready.exit` field of `/app-control:drive`'s report. `/app-control:map check` reports a `ready-listing` finding for a Ready command whose last stage is a bare listing, and create fixes each one before its proof.

## [0.17.4] - 2026-10-29

### Fixed

- `/app-control:map refresh`: a pass now switches to the upkeep branch, creating it from the default branch or merging the default branch into it, before the source wave and the live pass, so its corrections describe the tree the upkeep pull request ships. The dirty-tree checks and their blocked outcomes, and a legacy conversion's dirty-map check and attended ask, run before that switch, a refused merge is aborted, and a ticket-branch pass still stays on its branch. Every pass, blocked early or not, switches back to where it started, and a clean pass records its skip state only after that return.

## [0.17.3] - 2026-10-29

### Fixed

- **The `map-refreshes-each-control-skill` eval case passes a correct refresh plan.** Its judge failed every correct reply: the criteria asked the reply to commit and switch, while the prompt forbids both, so the judge failed a plan for not running; and they required each upkeep branch cut from `main`, where the refresh rules cut it from the fetched default-branch tip. The criteria now judge the plan, accept the fetched tip and the documented fallback when no pull-request tool is available, and still fail a shared branch or pull request, a second branch cut from or merging the first, a missing return to `main`, or asking which skill. The scaffold now adds the `origin` remote the pass fetches from, and the prompt states it.

## [0.17.2] - 2026-10-28

### Fixed

- **The `map-refreshes-each-control-skill` and `map-reports-legacy-upkeep-branch` eval cases state a clean working tree in the prompt.** A stray file in the eval workspace, such as a `.gitconfig`, no longer counts as an untracked change that blocks the refresh, and each scaffold keeps `.gitconfig` out of `git status`. Each case's description now also says a run needs `--scaffold`. Without that flag the workspace stays empty and both cases score near zero.

## [0.17.1] - 2026-10-28

### Fixed

- `/app-control:map refresh` started on a ticket branch commits its doc-drift corrections on that branch and opens no upkeep pull request, so the ticket's pull request carries them and they merge, or are dropped, with the code they describe. Before, the corrections went to an upkeep pull request cut from the default branch, which could merge ahead of the ticket or without it. A pass started on the default branch keeps the upkeep branch and its one pull request. On a ticket branch, a legacy-map conversion still rides the upkeep pull request and a flat-to-folder conversion is blocked until it runs from the default branch; a detached HEAD off the default branch's tip commits nothing.

## [0.17.0] - 2026-10-28

### Added

- The control-skill contract has a size budget: 16,000 characters for the hub and 4,000 for each feature file, counted the way `/skill-quality:check listing-budget` counts. `/app-control:map check` reports a file over its budget with the new `size-budget` rule, and `/app-control:map create` reports any it wrote as a warning that stops nothing.

## [0.16.1] - 2026-10-28

### Fixed

- `/app-control:map refresh` switches back to the branch it started on after every pass, not only between control skills in a multi-skill pass. A one-feature refresh called from `/testing:run-e2e` or `/verification:confirm` on a ticket branch no longer leaves the caller on `control-skill-upkeep/*`. From a detached HEAD, such as a CI checkout, it returns to the starting commit.

## [0.16.0] - 2026-10-27

### Added

- `scripts/build_capture_script.py`, with `scripts/build_capture_script.test.sh` beside it, builds the shown capture script for `/app-control:drive`. It checks the launch record's pid, uid, start time and command line hash against `/proc` and the caller's uid, resolves a wrapper's one child with `--child`, or binds a pid the person names with `--attach-pid`. It writes the script to a new file and prints each checked process and the script. The script reads `starttime` from the fields after the last `)` of `/proc/<pid>/stat`, rechecks every pid before the recorder and again after it exits, and deletes the capture and exits 3 on a difference. An elevated recorder that writes a `<file>` writes it into a new directory the elevated user makes; the script copies it to the capture path as the user running it, so the captured process cannot redirect the elevated write through a symlink.

### Changed

- `/app-control:drive` runs a pid-bound capture's recorder only through the built script and shows the builder's full output before the yes. A `cpu` or `heap` recorder that takes a pid now gets the same binding and recheck as `threads`. An elevated attach records the attached pid's uid, start time and hash when its script is shown, and the script rechecks them.
- **Breaking on hosts other than Linux:** a `cpu` or `heap` capture whose recorder takes a pid, and an elevated attach, now record `blocked: pid binding covers Linux only, not <platform>` on macOS, Windows and any other host that is not Linux, since the binding reads the Linux process table.

### Fixed

- On macOS and Windows a `threads` capture records `blocked: pid binding covers Linux only, not <platform>`. Before, it was blocked with no reason named. An unattended capture whose launch record holds an invalid pid now records `blocked: launched process no longer matches` before `blocked: capture needs elevation`.

## [0.15.0] - 2026-10-27

### Added

- The control-skill contract's hang (`threads`) row now names an all-thread dump command for JVM (`jcmd` `Thread.print`), .NET (`dotnet-stack report`) and Linux native (`gdb` `thread apply all bt`), each against the launched `<pid>`, and reads n/a for Node.js. Each new tool has a manual pointer with an as-of date and a recheck trigger. Go stays "not yet": its goroutine dump is served on the app's own endpoint, which drive's pid binding cannot hold to the launched process.

## [0.14.1] - 2026-10-27

### Fixed

- `/app-control:drive` names how to get `python3` for the integrated-app pin check: app-control now declares it in `prerequisites.json`, and drive runs the bundled checker for the install command when it is missing.

## [0.14.0] - 2026-10-27

### Added

- The `app-control:source-reader` agent, whose tool list holds Read, Grep and Glob only, for the `/app-control:map refresh` source wave.

### Fixed

- `/app-control:map refresh` sends its source wave through `app-control:source-reader`, so a subagent reading app source can no longer edit, write or run anything; before, the read-only limit was only an instruction in its prompt. When the agent does not resolve, the pass is blocked rather than sent through another agent. Each prompt now opens with the untrusted-content framing and quotes every repository value inside the item-content-trust fence. The working-tree tripwire is named a backstop, and the report states what it cannot see: writes under `.git/`, to ignored paths and outside the checkout.

## [0.13.0] - 2026-10-27

### Added

- `/app-control:drive`'s `report.json` gains `secrets_mark`: one entry per raw capture, and per report file once it holds a command line, with its path, the "may hold secrets; do not commit" mark and whether the run directory sits unignored in a git working tree.

### Changed

- `/app-control:drive`'s Pid binding rules move to the `drive/reference/pid-binding.md` spoke with only their links adjusted; the hub's launch row, `threads` capture row, `threads` rule and cleanup rule link it.

### Removed

- The control-skill contract's manual pointers for dotnet-stack, GDB `thread apply all` and `GOTRACEBACK`, since no `threads` row names those tools. The dotnet-trace and dotnet-gcdump pointers stay.

## [0.12.2] - 2026-10-27

### Fixed

- `/app-control:map refresh` takes a listed pull request as the upkeep pull request only when it is from the repository itself. A fork's pull request on a same-named branch makes the outcome blocked and is named in the report, and the pass pushes nothing.

## [0.12.1] - 2026-10-27

### Added

- Eval cases for a plugin control skill found only through a manifest path: a plugin eval case with a skills-folder plugin whose `commands` map points `control-shop` at a file outside `commands/`, and skill eval cases with a listed plugin whose `commands` path names a non-default folder beside a stale `commands/` file, and one whose `skills` path names an extra folder; and a plugin eval case where a skills-folder plugin's control skill, the repository's only one, is used as a project control skill when no app is named.

### Fixed

- `/app-control:drive` now finds a plugin's control skill at a path the plugin's manifest names. For each listed plugin it searches the skill and command files the plugin loads from its default folders and its manifest's `skills` and `commands` keys, located as the manifest reference says, keeps or drops a `commands` map entry's `source` file by the entry's key, and reads no path outside the plugin folder. A plugin kept in the repository's skills folder is searched the same way and stays a project control skill, so it still beats an installed plugin's control skill for the same app. Before, such a control skill was missed and drive fell back to its no-control-skill recipe.

## [0.12.0] - 2026-10-27

### Added

- The control-skill contract gains an "Environments" section. Environment entries (`url`, dependency `services`, `extends`, a `writes` policy per write of `never`, `attended` or `unattended`, and `production: true`) come only from `config/defaults.json` committed at HEAD. The local, environment-variable and flag layers may select an environment by name, never add or redefine one; the driver CLI refuses such a layer with exit 4. An entry that extends a production entry stays production.
- The contract gains an "Integrated apps" section: a system whose pages a journey crosses, such as a separate identity server, gets its own control skill, and its steps are included by reference as `<app>:<path>`. The `checkouts.<app>` setting holds the path of another repository's local checkout; when it is unset or wrong, the run stops before launching and names the setting and the repository to clone. Committed config pins each such app by commit SHA in `pins.<app>`; the run stops before launching, and again before each included `cli:` call, that app's launch and its Ready, unless the checkout holds that commit, its HEAD and its control skill folder match it byte for byte (no index flags, filter attributes, replace refs, fsmonitor or inherited `GIT_*` variables, no symlink out of the folder; CRLF is the only normalization) and the folder holds no untracked or ignored file other than its `config/local.json`; that app's config and floors are read at the pin. `/app-control:drive` runs this check with the bundled, tested `scripts/verify_pin.py`. An unset pin tells the person to commit `pins.<app>`, for example through `/app-control:map`, which writes a pin only for a commit on the default branch of the hub line's repository URL. An included `cli:` step runs the owning app's `cli/` with that app's config, a minimal environment holding that app's credential variables (never the hub's own or a loader or interpreter variable), `--environment` set to the mapped environment (checked against its `--json`), and `--kind` set to the include's kind. An included step runs under the owning app's committed floors, enforced by its CLI; the including control skill can tighten it only through the include's `kind` or by leaving it out. A driver CLI writes nothing inside its control-skill folder, so the untracked-file check does not stop a second run, turns bytecode off itself, and loads code only from that folder plus dependencies pinned with integrity hashes by a lockfile there, installed outside the folder into a new directory for each run.
- `<environment url>` and `<<service> service url>` placeholders in Launch and Ready are filled as one argument, validated as an http(s) URL with no shell metacharacters, and run without a shell; a `.cmd` or `.bat` program is refused.
- `report.json`'s `launch` is a list with one entry per launched app, and cleanup stops each. A capture binds to the entry whose `app` is the app of the control skill owning the Capture row it uses; more than one such entry is `blocked:`, naming the apps.
- `## Capture` can hold one row per tier (such as browser and server). `/app-control:drive capture` records each tier's row with its own tool, and the tier is part of the artifact name.
- `/app-control:drive ready` checks each dependency service of the selected environment: that it answers, and, where the app shows its target, that the app sends to it. `report.json`'s `ready` gains `environment` and `services`.
- `/app-control:map create` asks for each related system's repository and for which environment is production. It writes environment entries and an Integrated apps hub line, and writes nothing into another checkout except the objects and `FETCH_HEAD` that the Pin rule's fetch writes.

### Changed

- **Breaking: a new Write grants floor covers every write, in every environment.** Every write command takes `--step <id>`, the step's unprefixed id (or the command name without a steps file). The CLI binds the key to the step's `cli:` command at HEAD (or the command of that name), refuses a command whose non-reserved arguments differ, and applies the strictest committed grant among every key bound to that command; a missing or unknown id, an unlisted one, `never`, or `attended` without `--attended` exits 4. A write to an environment not marked production that ran before without a grant is now refused until committed `writes` lists its key. External systems take a `systems` entry per environment, committed only.
- **Breaking: step ids are unique across all of a control skill's own steps files**, not only within one run, and no step id equals a `cli/` command name. A repeated id stops the run before anything starts.
- **Breaking: every driver CLI command accepts `--kind write` and `--kind send`**, which only tighten: the command is then held to that kind's floors as well as its own. A CLI that rejects the flag fails every step an include marks with a `kind`.
- The Production floor now states that `--yes` needs `--attended`, so no config turns on an unattended production write.

## [0.11.0] - 2026-10-26

### Added

- The control-skill contract gains a "Steps files" section: a feature may keep its Drive steps in a machine-readable file whose format stays the project's choice. Step ids are unique after includes expand and use letters, digits, `-` and `_` only; a repeated or malformed id stops the run before anything starts. Includes stay inside the control skill's own directory. An include can carry `prefix` (one file included twice with unique ids), `with` (parameter values for that include only; an undeclared name stops the run), `kind` (added to every included step, never removed) and `finally` (steps that run after a failure, where a write's reset goes). An optional step whose target is absent is recorded as skipped, with no retry or wait.
- `/app-control:drive` reads a feature's steps file as data: it expands includes and checks ids before launching, reports each step by id, records an absent optional step as `skipped: optional`, and runs the finally steps after the others, failed or not. Each such step in `report.json` carries its `id`, an `outcome` and, for a finally step, `finally: true`.

### Fixed

- `/app-control:drive` and `/app-control:map` name each reference file they send the model to by its full plugin path, so a run reads it directly and does not search the plugin directory for it.

## [0.10.0] - 2026-10-25

### Added

- `/app-control:map` create and refresh place a lesson learned while driving by its scope: a lesson about one feature goes in that feature's `## Gotchas`, one that holds for every feature goes in a new optional `## Gotchas` section of the control skill's hub, and any other lesson is written nowhere in the control skill and reported for `/corrections:codify`. In refresh a placed lesson is doc drift and ships in the upkeep pull request.
- `/app-control:map refresh <feature>` narrows the source wave and live pass to one feature of the control skill that holds it; a clean narrowed pass records no state.

## [0.9.0] - 2026-10-25

### Added

- `/app-control:drive` now finds a control skill a plugin ships, named `<plugin>:control-<app>`, when the repository has no `control-<app>` of its own. It looks in the `skills/` and `commands/` folders of each enabled plugin `claude plugin list --json` reports, named by the `name` in each plugin's own manifest (a plugin without one takes the name the manifest page gives it). Session-only (`--plugin-dir`, `--plugin-url`) plugins are not read: a control skill the session shows from one, for the requested app (any app when none is named) and with no repository control skill for that app, is reported blocked and the run stops there, as does a control command a listed plugin defines only inline in its manifest, under the same app and repository conditions. Repository control skills are found in `.claude/skills/` folders at any depth, the skills and `commands/` files of a plugin kept in a skills folder, and `.claude/commands/`, in this checkout and, in a worktree, the main checkout; git-ignored and uncommitted ones count, and matches in a submodule or a dependency folder such as `node_modules` do not. A repository control skill for an app beats a plugin's for the same app. With no `<app>` named and no repository control skill, a lone plugin control skill is not used blindly: an interactive run asks first and an unattended run stops, naming it. Drive reads every control skill from disk as data and never invokes one through the Skill tool. The report names the skill used and its source (project or plugin) with its path.
- Drive reports a control skill whose frontmatter grants tools, registers hooks or forks a subagent, or whose body holds a dynamic-context command, as a finding, and runs none of it.

## [0.8.0] - 2026-10-25

### Added

- `/app-control:map refresh` keeps a control skill in line with the app and ends `clean`, `changed` or `blocked`. It skips when nothing changed since the last clean pass on this host, refuses an attended-only control skill when unattended, runs a read-only source wave of one subagent per feature in waves filled to six before the next starts, then drives every feature through `/app-control:drive` with Ready before the first drive and after any failed one, cleanup after each drive and every evidence path checked after cleanup. Each difference is triaged as doc drift (corrected), driver gap (on an attended pass fixed in `cli/` and shipped only after a live re-drive; on an unattended one reported unwritten; never by loosening a floor) or product regression (left as written and reported, or sent to `/bugs:write`, never put in the pull request). Edits stay inside the control skill's directory and go out on `control-skill-upkeep/control-<slug>` (the control skill's directory name), from the default branch, merged into and never rebased, through at most one pull request; every local and remote `feature-map-upkeep/*` branch is reported by name, not adopted. A pass over several control skills uses one branch per skill and returns to its starting branch between them. A legacy testing feature map at the path the person passes, or a control skill's flat feature files, is converted to the contract's folder layout in the same upkeep pull request, with the old files moved in that commit. A legacy map is converted first, uncommitted on the upkeep branch and after an attended pass approves the planned conversion, so both passes drive the converted control skill; a tracked legacy map with uncommitted changes blocks the conversion, and a pass that stops before the commit deletes what the conversion created, restores the legacy files from a copy taken outside the checkout before the first write, and returns to its starting branch. Reauthored from the upkeep loop, its three live-pass invariants and its triage of pstack's `maintain-verification-skill` ([cursor/plugins](https://github.com/cursor/plugins), MIT).

## [0.7.0] - 2026-10-25

### Added

- `/app-control:map check` reports where a control skill breaks the contract and edits nothing. A bundled script prints one `<rule> | <path> | <detail>` line per structural finding: an index line that names no feature file, is dead, duplicated or missing, or miscounts its entry points, a source glob that matches no file or leaves the project root, a feature README whose sections are missing, extra or out of order, an entry point with no `driven` marker or a `not driven` with no reason, a relative link that resolves to nothing, and a `shared/` item used by fewer than two features or lacking its `Why shared:` line. The model then reports any section that copies a recipe instead of naming it. The report carries no verdict word.
- The control-skill contract gains a "Shared items" section: `shared/` holds only what two or more features use, each item a direct child of `shared/` that a feature uses by naming `shared/<item>`, with a `Why shared: <reason>` line in its `README.md` or in the file itself.

## [0.6.0] - 2026-10-24

### Added

- `/app-control:map create` generates a project's control skill: it walks fixed discovery rows over the repository before asking anything, asks only what discovery left open (through `/planning:interview` when installed), writes the hub, feature folders, config, driver CLI and one pointer in the repository's source instruction file, then proves it once through `/app-control:drive` and checks the evidence survived and no process it started is alive. The control skill is written only to `.claude/skills/control-<slug>/`, where drive finds it, with every path's real location checked inside the repository. `--unattended` is a dry run that writes nothing and never guesses a safety answer. Reauthored from the create-and-prove flow of pstack's `create-verification-skill` ([cursor/plugins](https://github.com/cursor/plugins), MIT).
- The control-skill contract gains three sections: writing the driver CLI (through `/developer-experience:build-cli` when installed, else a documented script), config layered from committed `config/defaults.json` through `config/local.json`, environment variables and flags with each value's layer reported, and safety floors that ship safe (an empty recipient allowlist, one sign-in attempt per account per run, read-only production, no unattended writes), loosen only in config committed at HEAD, and are enforced by the generated driver CLI (all but the per-run sign-in count, which the caller keeps), which refuses a loosening from any other layer with exit 4. Credentials always come from environment variables and are reported by variable name and set or unset, never by value.

## [0.5.0] - 2026-10-24

### Changed

- Moved the control-skill contract to `reference/control-skill.md` at plugin level. Feature files are now `features/[<module>/]<feature>/README.md` with Parts, Sub-features, Entry points, Reset, Drive and Gotchas sections (`## States` is gone), and `/app-control:drive` resolves a feature id to its folder README, then to a legacy `features/<id>.md`.

## [0.4.0] - 2026-10-24

### Added

- `/app-control:drive capture --kind threads` records a stack of every thread for a hung process, with py-spy dump for Python named in the control-skill guidance's hang row; the other runtimes read "not yet". A `threads` capture always takes the elevated route: a shown script when interactive, `blocked: capture needs elevation` when unattended, with no attempt run first.
- Pid binding: the launch step records the launched process's pid, owner uid, start time (the process table's integer), command line and the command line's sha256 in `report.json` (`launch`). The record is data: only those integers and that hash enter a command or the shown script, never the command line text. Before any command that touches the pid, drive re-reads the values and goes on only when the uid, start time and hash match exactly and the recorded uid is the invoking user's. The shown script carries the integers and hash as literals, repeats the recheck as its first lines (the wrapper child included) and exits 3 on any difference, failed read or missing hash tool before its one recorder command (a recorder exit of 3 is remapped); every uid field must match, and the hash covers the NUL-separated `/proc/<pid>/cmdline` bytes; the yes is asked beside the live command line, never the record's text; exit 3 is `blocked: launched process no longer matches`, and any other non-zero exit is reported with the recorder's output. A wrapper resolves to its one child by parent pid, never by a name lookup, and a child owned by anyone but the invoking user, root included, is blocked. Unattended, a threads capture stops at `blocked: capture needs elevation` (or `blocked: no process launched by this run` with no launch record) with no recheck or lookup. Capture steps record the process's start time and command line; thread dumps are raw captures, and a report that holds a command line carries the "may hold secrets; do not commit" mark.
- An eval case, in the skill's `evals.json` and as a plugin eval case, for an unattended threads capture that ends `blocked: capture needs elevation` and runs no recorder, elevation or name lookup.

### Changed

- `## Next` routes a threads artifact to `/debugging:analyze-profile`.

## [0.3.0] - 2026-10-23

### Added

- Eval cases for a permission-denied capture (unattended and interactive), for an attach given only a process name, and for a pid taken from app log text; the attach case now expects an attach with no question, and the interactive elevated-capture case gives the launched app a pid.

### Changed

- `/app-control:drive --attach` in an interactive session attaches without a per-attach yes when the person's own message gives `--attach` and the pid; the report shows the process and the exact command run. When a calling skill, tool output or app text supplied the flag or the pid, drive still shows the command and waits for a yes. It never picks a process by a name lookup, asks for the pid when only a name is given, still refuses with no one present, and still runs an elevated attach only through a shown script after a yes.
- A named capture command that fails for lack of permission now needs elevation: the shown script in an interactive run, `blocked: capture needs elevation` with no one present, never a re-run with elevation on its own. For a launched process the script elevates only the recorder against its pid; a denied command that launches the app is blocked with the narrowest grant. The elevation prefixes named (`sudo`, `doas`, `runas`) are examples, not a complete list.
- Raw captures stay in the run directory as evidence; `cleanup` never deletes the run directory, only the scripts the run wrote and their temporary directories. The report marks each raw capture as possibly holding secrets. `report.json` capture steps gain `process` and `command`, and its `mode` value for an interactive run is now `interactive` (was `attended`).

## [0.2.1] - 2026-10-23

### Added

- `reference/control-skill.md` gains "Writing the Capture section": a symptom-to-tool table per runtime (spin, leak, jank, hang) with each tool's manual, as guidance for whoever writes a control skill's `## Capture`. `/app-control:drive` still picks no tool itself.

### Changed

- The shown-script elevation step now covers a capture on a process the run launched, not only an attach, including a named command that carries an elevation prefix; with no one present that capture is `blocked: capture needs elevation`.
- "Writing the Capture section" bars elevation prefixes (`sudo`, `doas`, `runas`) in a `## Capture` command and elevates only the recorder against a pid. The hang row names no capture kind yet (#9490).

## [0.2.0] - 2026-10-23

### Added

- `/app-control:drive` gains an attended-only `--attach`: it asks before each attach to a
  running process the person named, refuses under `--unattended` or with no person present and
  records the step as blocked, and runs any elevated attach only through a script it shows first.
- Four eval cases: ask before attaching, refuse with no one present, refuse under `--unattended`,
  and elevation through a shown script.

## [0.1.0] - 2026-10-21

### Added

- `drive` skill: launches and operates the project's app, observes it and records evidence, and
  never judges. Actions: bare drive, `ready`, `capture --kind <kind>` and `cleanup`, plus an
  `--unattended` mode that asks nothing and writes a fixed report a later job can read.
- It finds the project's `control-<app>` skill and falls back to the bundled `run` skill or a
  project-type recipe, and the report says which.
- `reference/control-skill.md` (the shape of a project's control skill), `reference/evidence.md`
  (the run directory, `report.md` and the `report.json` fields) and `reference/project-types.md`
  (the fallback recipes).
- Evals: four cases for the fallback line, a capability gap, a verdict-free report and an
  instruction found in app text.
