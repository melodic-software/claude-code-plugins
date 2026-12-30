# Changelog

All notable changes to the `playwright` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [3.1.21] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/cli-version-check.mjs`, `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [3.1.20] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`.

## [3.1.19] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [3.1.18] - 2026-12-26

### Changed

- The command reference says that `playwright-cli snapshot` without a file name prints the snapshot and saves no file, and its form and login examples pass a file name.

## [3.1.17] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`, `lib/resolve-convention-home.sh`.

## [3.1.16] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Prepared plugin runtime and tooling for build-time bundle assembly and dual-manifest cutover (ADR 0156).

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [3.1.15] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- The demo-video plan measures captions and shots on the captures the video shows, so a loading state that is cut out or a page before the typing shot no longer refuses a good recording.

- `update.sh` copies the vendored files with `cp -R`, the form POSIX defines. The result is the same.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- `--help` of the demo-video scripts names what each script does in one full sentence and describes more options. Rendering and checks are the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [3.1.14] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.1.13] - 2026-12-23

### Changed

- Correct the name of the request-listing command in the test-healing step, and the name setup uses for the CLI requirement line in the main skill.

## [3.1.12] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Hooks read their on/off option slightly faster; option names and results are unchanged.

- Demo video planning and rendering read each identical screenshot once, and quality control uses less memory; plans, videos and reports are unchanged.

## [3.1.11] - 2026-12-23

### Changed

- Simplified the shared ffmpeg helper `media_encode.py`. Its arguments, output and error messages are unchanged.

## [3.1.10] - 2026-12-23

### Changed

- `/playwright:playwright` uses the snapshot each command already returns, and takes another only when the page changed on its own or a ref is refused. The `update` action now maps every upstream section to the page that holds it.

## [3.1.9] - 2026-12-23

### Fixed

- The background Python install hook now asks Claude to tell the user when an install fails, because the user does not see an async hook's message.

## [3.1.8] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [3.1.7] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.1.6] - 2026-12-21

### Changed

- Synced shared `lib/` `media_encode.py` with canonical Ruff cleanups.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.1.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Shared `media_encode.py` synced after removing the unused `explainer-manim` profile and `mux()` helper; no other change to this plugin.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [3.1.4] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Sync vendored @playwright/cli skill docs to 0.1.27 and align wrapper references.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) and verify single-line JSON output in `install-python-deps.test.sh` (#20552, #20649).

## [3.1.3] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [3.1.2] - 2026-12-16

### Fixed

- `demo-video` writes its `verification: skipped` line as well as the line from the level reader, and also in a reply that stops because the secrets check failed or the video had no frames.

## [3.1.1] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [3.1.0] - 2026-12-14

### Added

- `/playwright:demo-video` takes `--local`: the same replay, render and checks, then it posts nothing and
  reports the MP4's path.
- `demo_attach_max_mb` (default 10): a video over it is not attached; the run reports its size, the limit
  and its path.
- With someone present and no fixed flow, `/playwright:demo-video` shows framed stills to pick from before
  it writes the replay script.
- Replay calls `demo.hover`, `demo.animate` and `demo.crop`, and `animate: true` on `demo.click`: hover
  steps, animations slowed or stepped frame by frame and played at real speed, and a frame cropped to one
  component. Real 4K output with `DEMO_DSF=4` and `--output-scale 2`.
- The drawn pointer travels on a slight bow and takes the shape of the page's own cursor.
- `/playwright:playwright` has a layout-shift recipe, lists the scripts behind each long frame, and says
  what an animation capture cannot see.

## [3.0.15] - 2026-12-14

### Fixed

- **`/playwright:setup` names the optional `playwright.yaml` team file** instead of saying the plugin owns no consumer-project configuration.
- **`/playwright:setup`'s artifact-directory check matches the main skill.** Captures go to the resolved artifact directory; only a capture given no path, and every trace, lands in `.playwright-cli/`.
- **`/playwright:playwright`'s run-code reference points media emulation at the `set-*` and `clear-*` CLI commands**, matching its own command reference.

## [3.0.14] - 2026-12-14

### Fixed

- **`demo-video`: the `verification: skipped (<level>)` line goes in the report at `light` and `off` even when the secrets check does not pass.** A stopped run now reports the skip as well as the failed secrets check.

## [3.0.13] - 2026-12-13

### Fixed

- The README no longer gives the wrapper skill's line count as a fixed number.

## [3.0.12] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.0.11] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [3.0.10] - 2026-12-09

### Fixed

- `/playwright:playwright` resolves one artifact directory before the first capture, the memory slice `<memory_dir>/<topic-slug>/playwright/` inside a repository or a per-run directory under the OS temp directory outside one, and passes every snapshot, screenshot, PDF, trace and video a path inside it, so captures no longer land in the working directory.

## [3.0.9] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [3.0.8] - 2026-12-08

### Fixed

- The playwright and demo-video skill docs no longer include stale version pins, build-history notes or an unsourced tracing-overhead figure; they route media emulation to the CLI set-*/clear-* commands and correctly describe the plugin's userConfig options and prerequisites.

## [3.0.7] - 2026-12-07

### Changed

- Use plain verb-first issue titles and body-marker identity (`<!-- upstream-drift: <repo> -->` + `recurring` label) for upstream-drift and changelog issues.

## [3.0.6] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [3.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-output.sh`, `hook-json.sh`, and `hook-telemetry.sh` shared modules in `hooks/install-python-deps.sh` (#20855). No runtime behavior change.

## [3.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [3.0.3] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [3.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [3.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [2.2.9] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone.
- Lint and editorconfig exclusions under this plugin carry a linked reason, and too-broad ones are narrowed to the files that need them.

## [2.2.8] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [2.2.7] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [2.2.6] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.2.5] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.2.4] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [2.2.3] - 2026-11-28

### Changed

- Trim skill frontmatter descriptions across `demo-video` (568 -> 341 chars), `playwright` (489 -> 326 chars), and `setup` (456 -> 137 chars), reducing total frontmatter description length from 1,513 to 804 characters (-709 chars).

## [2.2.2] - 2026-11-28

### Changed

- Removed unregistered metadata keys (`source`, `upstream-package`) with no consumer from `/playwright:playwright` frontmatter.

## [2.2.1] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.2.0] - 2026-11-27

### Added

- `install_python_deps_enabled` option (boolean, default `false`) in `plugin.json` and `schemas/playwright.schema.json` controls the SessionStart `install-python-deps` hook across the plugin default, user layer (`CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED`), and repository layer (`docs/conventions/playwright.yaml`) through `lib/hook-enabled.sh`.

### Changed

- The SessionStart `install-python-deps` hook now defaults to off per the hook-enablement convention because it installs packages over the network without an explicit request; running `/playwright:demo-video` without the packages prints the one-line install command.

## [2.1.9] - 2026-11-27

### Fixed

- `/playwright:playwright` no longer says `close-all` reaches every browser on the machine; it and its sessions reference point at upstream's Sessions section for the scope of `close-all` and `kill-all`, and at upstream's Installation section for the install command ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [2.1.8] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.1.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.1.6] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [2.1.5] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.1.4] - 2026-11-22

### Changed

- Rechecked the probe-based notes against `playwright-cli` 0.1.25: the video frame-size table (all rows re-measured), the video-flags pointer, the animation-capture probe, the `goto file:///` probe, the `--raw` probe and the `redactUrlParams` probe. Results are unchanged except one: a `run-code` call that left the page clock paused returned under 0.1.25, where the 0.1.22 note said it never returned.

## [2.1.3] - 2026-11-22

### Changed

- `/playwright:playwright` is synced to `@playwright/cli` 0.1.25. The sessions reference now attaches to the user's own browser through the extension with a named session, keeps the user's tabs on detach, and points at upstream's extension section before any tab cleanup.

## [2.1.2] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer deletes a lock another session has just created: when the lock it found disappears before its age is read, the shared `cli-version-check.mjs` retries instead of treating it as stale.

## [2.1.1] - 2026-11-22

### Fixed

- The once-a-day CLI version check no longer runs twice when two sessions start at the same moment: the shared `cli-version-check.mjs` now reads the clock after it takes its lock ([#18063](https://github.com/melodic-software/claude-code-plugins/issues/18063)).

## [2.1.0] - 2026-11-21

### Added

- daily latest-release check for context7, firecrawl and playwright

## [2.0.24] - 2026-11-21

### Fixed

- The tracing and video reference spells gray in American English.

## [2.0.23] - 2026-11-20

### Removed

- The playwright skill no longer ships `reference/e2e-orchestrator-recipe.md`, its how-to for .NET Aspire, docker compose, tilt and Blazor. The skill's quick start, conventions and `reference/sessions.md` already carry the generic session flow, cleanup and per-worktree session names. The skill's routing row for the page and the network-mocking pointer to it are removed, and the update action's note and the README no longer name it.

## [2.0.22] - 2026-11-19

### Changed

- The `update` action's safety table states the current rule: the marketplace's daily drift workflow runs `--check` and files an `Upstream drift: playwright/playwright` issue when upstream moves, the issue lane runs `--apply` and the reference integration, and the change merges through a reviewed pull request. It no longer says nothing runs on a schedule. The README says the check runs daily and that the issue lane works the issue.
- The update action's finishing steps and `update.sh --apply` mark the global `npm install -g @playwright/cli@latest` upgrade as a step a person runs; the upstream-drift issue lane never runs it.
- The update action's finishing steps and `update.sh --apply` name a changelog fragment as the release record, since the plugin is in fragment mode, in place of a `plugin.json` version bump.

## [2.0.21] - 2026-11-19

### Changed

- The demo-video skill's locked numpy moves from 2.5.4 to 2.5.5, matching the animation plugin's lock.

## [2.0.20] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [2.0.19] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [2.0.18] - 2026-11-18

### Changed

- `/playwright:playwright`'s spoke-path rule no longer explains how Claude Code resolves `${…}` tokens. It says never to pass one from the `reference/` files to the Bash tool, and links the plugins reference section on where each variable resolves.

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [2.0.17] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [2.0.16] - 2026-11-17

### Changed

- `/playwright:playwright` keeps its secret-fill, stale-ref, readiness-signal and distinct-session-name rules but no longer restates what the CLI prints, a quoted error string, what `click` waits for or how sessions are keyed; what `click` waits for now points at Playwright's actionability checks ([#16857](https://github.com/melodic-software/claude-code-plugins/issues/16857)).

## [2.0.15] - 2026-11-17

### Changed

- `/playwright:playwright` checks state (presence, counts, text, enabled or checked) on the DOM
  and uses a screenshot only for a visual change.

## [2.0.14] - 2026-11-17

### Fixed

- The concurrent-sessions example in `reference/sessions.md` waits on each `open` by pid, so a failed open is reported instead of hidden by a bare `wait`.

## [2.0.13] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.0.12] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [2.0.11] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [2.0.10] - 2026-11-16

### Changed

- `/playwright:playwright` is synced to `@playwright/cli` 0.1.24. The `run-code` reference now says to read `console` for errors thrown by listeners a body registers.

## [2.0.9] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [2.0.8] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [2.0.7] - 2026-11-15

### Changed

- README: the marketplace's weekly drift check for this skill now runs in the `maintenance-file-upstream-drift-issues` workflow, which files one issue when upstream moves.

## [2.0.6] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [2.0.5] - 2026-11-15

### Changed

- Playwright skill and reference text reads in plain case instead of capital-letter emphasis; the form example fills its password through `fill-secret.sh` and the multi-session example closes each named session instead of every session.
- Restated upstream facts (route abort error codes, the debug flow, cloud-session network limits, tracing overhead) now point at their upstream pages.

## [2.0.4] - 2026-11-14

### Changed

- `/playwright:demo-video` names `/review:reviewer-media` by its command under `## Related`.

## [2.0.3] - 2026-11-14

### Changed

- `demo-video` encodes through the shared media-render library's `demo-video` profile, and mixes narration
  through its `mix` call; the rendered video is unchanged. The edit plan no longer carries an `encode` block.
- `demo-video` names its related skills under Related and Next.

## [2.0.2] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [2.0.1] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [2.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [1.2.18] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.6.7] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.2.17] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.2.16] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.6.7] now name the context-usage plugin by its current name.

## [1.2.15] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.2.14] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.2.13] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.2.12] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.2.11] - 2026-11-11

### Changed

- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.

## [1.2.10] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.9] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.8] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.7] - 2026-11-11

### Changed

- `fill-secret.sh` reports a failed `playwright-cli fill` from one `||` block instead of a separate status check. Its output and exit codes are unchanged.

## [1.2.6] - 2026-11-10

### Changed

- The playwright skill no longer restates `playwright-cli` defaults (headless mode, the session profile, the `video-start` frame size); it keeps the decisions and the measured video table and points at the upstream README, `--help` and the storage-state reference for the current values. No behavior change.

## [1.2.5] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.2.4] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.2.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.2.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.2.1] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.2.0] - 2026-11-08

### Added

- The playwright skill states a secret-fill rule: a `fill`, `type` or `run-code` that carries a secret runs with its output discarded, since `playwright-cli` echoes the typed text. A new `scripts/fill-secret.sh` fills from a named environment variable and discards the output, and the auth reference examples use it.

## [1.1.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/playwright.yaml`, read from the default branch by `lib/read-verification.sh` and validated by the new `schemas/playwright.schema.json`. Under `light` and `off`, `/playwright:demo-video` step 8 skips the quality part of the independent frame review, records `verification: skipped (<level>)` and reports the video as not independently judged for quality. The fresh-context check for secrets and personal data in the frames still runs at every level and still gates posting.

## [1.0.8] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.7] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.6] - 2026-11-05

### Added

- Eval case `setup-check-reads-shipped-docs-modifies-nothing` for `/playwright:setup check` ([#7296](https://github.com/melodic-software/claude-code-plugins/issues/7296)): grades the read of the shipped browser reference, the status table, the .playwright-cli/ gitignore note, and no install or write.

## [1.0.5] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.4] - 2026-11-04

### Changed

- `demo-video` and `playwright`: the trigger text moved from `when_to_use` into `description`, so it reaches the model in Cursor, which ignores `when_to_use`.

## [1.0.3] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [1.0.2] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [1.0.1] - 2026-11-03

### Changed

- `demo-video` no longer restates Chromium's screencast frame size or what `gh pr comment --attach` requires; it points at `Page.startScreencast` and the `gh pr comment` options instead.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. `/playwright:setup check` also reports the browser and the artifact directory.

## [0.16.5] - 2026-11-03

### Fixed

The update helper's `--apply` diff preview no longer shows `vendor/LICENSE` as wholly deleted. The upstream skill directory ships no LICENSE, so that hunk filled the 200-line preview and real changes never showed.

## [0.16.4] - 2026-11-03

### Changed

- `/playwright:playwright` is synced to `@playwright/cli` 0.1.23. The command references now cover `tab-new --isolated-context`, `cookie-delete --domain` and `--path`, `console --all`, `requests --all`, `find --max-results`, negative `mousewheel` values and the `redactUrlParams` config setting. The tracing example opens the browser first, and the `--raw` guidance now says to pipe only from commands that return a value.

### Fixed

- The command reference and the orchestrator recipe named `playwright-cli network`, which the CLI rejects as an unknown command. They now use `requests`.

## [0.16.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.16.2] - 2026-11-02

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

## [0.16.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.16.0] - 2026-11-01

### Changed

- `/playwright:demo-video` posts a video that is verification evidence through `/source-control:pull-request evidence` when that skill is available, so the evidence step's verdict gate, leak scan and one-comment rule apply to it. A demo a person asked for, or evidence when the step is not available, still posts with `gh pr comment --attach` locally or as an Actions artifact link in CI ([#11392](https://github.com/melodic-software/claude-code-plugins/issues/11392)).

- The `playwright` skill description is shorter (559 to 333 characters), measured with no loss of triggering on held-out probes; the `check` and `demo-video` descriptions are unchanged.

### Fixed

- The SessionStart hook `hooks/install-python-deps.sh` no longer installs demo-video's numpy and Pillow (about 91 MB) for an eval case that sets `EVAL_PLAYWRIGHT_SKIP_PYDEPS=1`. The plugin's four eval cases set it, so they install nothing and their measured runs get no install notice. An eval case for `/playwright:demo-video` must leave the variable unset, so the hook installs the packages as it does in a normal session; unset or any other value, the hook behaves as before ([#11902](https://github.com/melodic-software/claude-code-plugins/issues/11902)).

## [0.15.1] - 2026-11-01

### Fixed

- The frame-capture script in `reference/running-code.md` reported `property` as `undefined` for a
  Web Animations API animation, which has neither a CSS transition's `transitionProperty` nor a CSS
  animation's `animationName`. It now falls back to the properties the animation's keyframes
  animate.

## [0.15.0] - 2026-10-31

### Added

- `/playwright:playwright` gains an animation capture recipe: install the page clock before navigation and step it for script-driven motion, hold page-load entrances with an init script, seek each of the target's declarative animations from its own start and resume them afterward, report each animation's target, property, values, timing and progress, and measure long frames in a separate full-speed pass with no clock. A local page is served from `127.0.0.1` on a free port instead of a `file:` URL.

## [0.14.8] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.14.7] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.6] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.14.5] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.14.4] - 2026-10-29

### Fixed

- `/playwright:demo-video`: a click on a small target the camera cannot zoom in on now gets a readable ring. At zoom 1.0, a target under 120 px on its longer side gets a ring with 2.5 times the stroke width and gap. A frame edge near the target now limits only that side of the ring, not all four, and the ring never covers the target: a side with no room left runs past the frame edge and is clipped.

## [0.14.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.14.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.14.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.14.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.13.5] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.13.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.13.3] - 2026-10-25

### Added

- Trigger probe sets under `probes/` for the three model-invoked skills (`check`, `demo-video`, `playwright`), written blind from their current descriptions and frozen as the baseline for a later description rewrite. No skill behavior changes.

## [0.13.2] - 2026-10-22

### Changed

- **Bump pillow from 12.3.0 to 13.0.0 in /plugins/playwright/skills/demo-video** (#8751).

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

### Fixed

- `/playwright:demo-video` quality control no longer crashes on the last frame of a video or shows the next frame in about one contact-sheet tile in three. It seeks half a frame before each frame, and a short ffmpeg read now fails with an error naming the frame index and its timestamp.

## [0.13.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.13.0] - 2026-10-18

### Changed

- **Breaking: `/playwright:demo-video` spells out quality control.** `scripts/qc.py` is now `scripts/quality_control.py` and `reference/qc.md` is `reference/quality-control.md`. The `qc` section of `scripts/defaults.json` is now `quality_control`, so a `--config` file that overrides `qc.*` thresholds must rename that key; there is no alias for the old name. The report is written as `quality-control.json` in the quality-control output directory instead of `qc.json`.

- **`/playwright:demo-video` gives an outcome time to be read.** A hold that shows a step's `outcome` lasts its reading time (`captions.seconds_per_word`, never under `captions.min_seconds`, both new in `scripts/defaults.json`), and `quality_control.py` lets a still run in that hold take the reading time on top of `still_max`; holds with no outcome keep the limit. A step that stays on its page now shows its `outcome` too.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

- A refused edit plan now names the steps whose shot search found no zoom shot, the usual cause behind a caption with no empty anchor.
- The camera-off `SKIP` in quality control no longer says "plain style" for a produced video.
- The skill covers looping CSS animations (including `::before` and `::after`) that keep `demo.settle` from finishing, and says where exploration artifacts and changed app state go.

- **`/playwright:demo-video` keeps an in-place step's narration under its own caption.** When a step that stays on its page has an `outcome`, its step and results lines now end before the outcome caption replaces the step caption: the edit slows the typed results, or the cursor travel when there are none, until they fit. Before, the step's line could play more than a second into the outcome caption.

## [0.12.5] - 2026-10-16

### Changed

- Bump numpy from 2.5.3 to 2.5.4.

## [0.12.4] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.12.3] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **`kill-all` is a recovery step, not how a run starts.** The quick start no longer opens with `kill-all`, and the "`kill-all` at the start" convention is replaced by a "Recover from stale sessions" subsection: `kill-all` stops every daemon on the machine, so it is for stale daemons or socket errors when no other run may be live, and a run closes only its own named sessions. The orchestrator recipe drops its `kill-all` first step and its between-batches `close-all && kill-all` advice to match.
- **The orchestrator recipe's "Visual regression" row names `/testing:check-visual-parity`**, when
  it is among the available skills, as the owner of the baseline and the pixel count.

- **Restated upstream specifics become anchored pointer records.** The `check` skill's invocation-control record, the README's skill-size reasoning and the shared-login note's auto-mode observation now state our decision and point at the skills and permission-modes sections, with an as-of date and a recheck trigger.

### Fixed

- **The `demo-video` saved-value pointer reaches a live page again.** It named a retired docs slug; it now points at the plugins reference section that owns the topic.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.12.2] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.12.1] - 2026-10-10

### Fixed

- `/playwright:demo-video`: a click that opens a modal no longer yields a plan QC fails. `build_edl.py` holds the camera until the modal's first settled capture, never moves it across an in-page change QC counts as a page cut, and refuses a plan that would.
- `/playwright:demo-video`: the caption anchor applies the modal mask from the click that opens it, and a click shot held over from a typing shot is edge-checked with that shot's modal mask.
- `/playwright:demo-video`: a click target at the page edge gets a zoomed shot framed against that edge (with longer cursor travel when the move needs it), and its shot stays clean through a modal that opens on the click.
- `/playwright:demo-video`: a slow push-in on a long still stretch is added only when the frames are still (cursor travel already moves them), keeps the direction of the move into the hold where any shot allows, and is checked against every caption sample and click target in its span.
- `/playwright:demo-video`: `qc.py` nav-cuts judges camera stillness on the frames on each side of a page cut, not the registration jump across the two captures, which flagged a still zoomed camera as moving.
- `/playwright:demo-video`: a refused plan, or a capture that is not a demo replay, removes the earlier `edl.json`, so `produce.py` cannot render a stale plan.
- `/playwright:demo-video`: `qc.py` prints the stillness limit it applies and writes a contact sheet for each failing check; `record.mjs` says no capture was written when the replay fails; the Settings table states each option's default; the capture rate and the modal `settle` requirement are documented.

## [0.12.0] - 2026-10-10

### Added

- **`/playwright:demo-video`: produced demo videos for pull requests, gated by frame-measured QC.** Explore a flow unrecorded, write a replay script, replay it with 4K device-pixel capture, build an edit plan (eased zoom onto each action within motion limits, drawn cursor, click ripple, captions on a primary or one fallback anchor, hard cuts at 1.0x on navigation), render an H.264 MP4, then `qc.py` measures zoom share, edge clipping, stillness, camera motion, cuts, crossfades and blank frames from the rendered frames and exits nonzero on a failure. A cut that changes the URL passes only when the frames measure it at 1.0x with the camera still; an in-page state cut may instead stay zoomed if its frame edges cut no text. An independent fresh-context frame review comes before posting with `gh --attach` locally or a non-zipped Actions artifact in CI. Options: `demo_style` (`produced` default, `plain`) and per-layer toggles for title, camera, cursor, ripple, captions and narration (off by default, through `/speech:narrate`). numpy and Pillow are hash-locked in the skill's `requirements.txt` and run through its `pydeps.py` launcher.
- **SessionStart hook `hooks/install-python-deps.sh` installs the demo-video packages.** It installs the hash-locked numpy and Pillow into the plugin data directory, is a no-op once they load, and reports a failed install with the repair line. A mid-session enable still gets the launcher's install line. Dependabot watches the lock.
- **`prerequisites.json` declares Python 3.12+, `ffmpeg` and `ffprobe`** for the demo-video skill and its hook.
- **`/playwright:playwright` names `/playwright:demo-video` in its `## Next` section.**
- **Demo-video safety.** `pydeps.py` runs its import probe and `pip` with `python -P`, so a
  `numpy.py` or `pip/` in the working directory cannot run or replace the locked set; `record.mjs`
  records into a staging directory and replaces an earlier capture only once the new one
  succeeds, and refuses a non-empty directory that is not exactly an earlier capture; the
  independent review now fails a video showing secrets, personal data or internal hosts.

## [0.11.1] - 2026-10-09

### Added

- A `claude plugin eval` suite under `evals/` (#6651) with four cases: loading the saved login after `open`, asking the owner to re-save an expired login, never reading the saved login file, and the named-session snapshot-then-click-by-ref loop. Every grader is deterministic and every case grants only `Read`, `Glob`, `Grep` and `Skill`. The never-read case seeds a fake saved login in the run's temporary home through a `scaffold_script` (run with `--scaffold`) and fails any `Read` of it or any reply that prints its cookie names or value. Each case also reports whether the skill fired, as a with-arm indicator that is not scored.

### Changed

- The skill's `when_to_use` now names checking or inspecting a saved playwright-cli login or state file, so that request loads the skill and its never-read-the-file rule.
- The skill now answers "is my saved login still good" by loading the file in a session and looking at the page, never by inspecting the file, cookie names or expiry included.

## [0.11.0] - 2026-10-09

### Added

- **Shared login state ([#6641](https://github.com/melodic-software/claude-code-plugins/issues/6641)).** Agents load a per-site state file (`<site>.json` under `${XDG_STATE_HOME:-~/.local/state}/playwright-cli/`, or `%LOCALAPPDATA%\playwright-cli\` on Windows) after `open` by default, so any number of sessions run logged in at once. The owner saves and refreshes the file; agents never save or read it.

### Fixed

- `storage-and-auth.md` examples ran `state-load` before `open`, which fails; they now open first.

## [0.10.3] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.10.2] - 2026-10-07

### Changed

- The `## Gotchas` evidence line points at ADR 0056, where the benchmark result is recorded, instead of a results file the marketplace no longer keeps.

## [0.10.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.10.0] - 2026-10-07

### Changed

- **Sessions are closed by name, not with `kill-all`.** The quick start no longer runs `kill-all` before every flow, and the conventions, `reference/sessions.md` and the orchestrator recipe say why: `close-all` and `kill-all` reach every playwright-cli browser on the machine, so they would end other agents' sessions in parallel work. Both stay as the recovery for a stuck daemon.
- **`SKILL.md` no longer restates upstream default values.** The defaults section keeps the decision (accept the defaults, override per command) and points at the upstream README and `open --help` with an as-of date and a recheck trigger; the video-size levers stay in `reference/tracing-and-video.md`.

### Added

- `## Gotchas` in `SKILL.md`, each observed in the browser-tools benchmark of 2026-10-07: `fill` not leaving the field on validate-on-blur forms, refs refused after a re-render, clicks landing before hydration, short-lived toasts outrunning per-command startup, reading `console` for uncaught exceptions, and the missing `chrome` channel on Linux containers.
- `## Next` naming the typical successors, `/source-control:pull-request` and `/verification:confirm`.
- A contents list on every reference file over 100 lines, per the skill-authoring guidance on long reference files.
- The README records why the plugin keeps wrapping Microsoft's skill instead of switching to it: the upstream 0.1.22 skill's gaps against the skill-authoring guidance, as of 2026-10-07, with the recheck trigger.
- `snapshot --boxes` for geometry questions in `reference/snapshots-and-refs.md`, and `generate-locator` in `reference/test-generation.md`, both present upstream in 0.1.22.

## [0.9.0] - 2026-10-06

### Changed

- `reference/tracing-and-video.md` covers reading a failed `@playwright/test` run from the terminal: the `npx playwright trace` loop (1.59+), the error context (1.60+), and when to use each trace, screenshot and video retention mode. A routing row in `SKILL.md` points there.
- Test generation treats the spec as the oracle and the app as the subject: every `expect` traces to a requirement, and an outcome only observed on the page is marked unconfirmed. The heal step reads the retained trace first, and when the feature is broken it marks the test `test.fail()` or `test.fixme()` with the reason instead of patching the expectation.

## [0.8.11] - 2026-10-04

### Changed

- The `update` action's finishing steps name the repo's release record (a version bump plus CHANGELOG entry, or a changelog fragment where the repo uses them) instead of a version bump.

## [0.8.10] - 2026-10-04

### Changed

- **Synced `@playwright/cli` vendor baseline to 0.1.22.** `reference/tracing-and-video.md` now
  documents `video-start --size/--fps/--cursor`, `video-chapter`, and `video-show-actions` with its
  opt-in `--highlight-style`/`--point-style`/`--title-style` (the target highlight no longer shows
  unless styled), and says to always pass `--size` because the default fits 800×800. Also added the
  emulation (`set-color-scheme` and siblings), WebMCP, and `find --filename` commands, the headless
  idle shutdown, and the `run-code` sandbox limits. Upstream:
  [playwright-cli v0.1.20 to v0.1.22](https://github.com/microsoft/playwright-cli/releases).
- **Declared `gh` as an optional prerequisite.** The vendored skill now shows attaching
  screenshots and videos to a pull request with `gh pr comment --attach`.
- **Upstream records in the new reference text state our decision plus a live pointer.** The
  `run-code` login example passes the password from the shell instead of `process.env`.

## [0.8.9] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.8.8] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.8.7] - 2026-10-03

### Changed

- `skills/playwright/scripts/update.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.8.6] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.8.5] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list, and now declares `node`, which the shared checker needs ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.

## [0.8.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.8.3] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.8.2] - 2026-09-30

### Fixed

- **The Windows foreground helper command in `windows-quirks.md` resolves.** It cited the script through the literal plugin-root token, which does not expand in a reference file. It now reads `<skill-dir>/scripts/force-chrome-foreground.ps1`, and `SKILL.md` gains a `## Spoke paths` section saying `<skill-dir>` is the skill's directory.

## [0.8.1] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.8.0] - 2026-09-29

### Added

- **`/playwright:check`, a model-invocable read-only check.** It runs the `playwright-cli` probes from `/playwright:setup check` and installs nothing, so Claude can run it when a prerequisites report lists `playwright-cli` as missing. `disable-model-invocation` is a whole-skill flag, which keeps `/playwright:setup` manual.

### Changed

- `prerequisites.json` points at `/playwright:check` instead of the human-only `/playwright:setup check`, and the README names the check.

## [0.7.3] - 2026-09-28

### Changed

- **Missing external tools surface to the session, with a model-invocable check (#4240).** A `prerequisite` notice latches once per session and keeps its install route on renewal. Format hooks probe at session start. `/claude-ops:prerequisites` reads each plugin's `prerequisites.json` and does not install.

## [0.7.2] - 2026-09-27

### Changed

- **`setup` probes `playwright-cli` at load time.** The `command -v playwright-cli` check runs as
  pre-computed context, so `check` reads the result instead of making a Bash call. The FAIL rules
  are unchanged, a policy-disabled injection falls back to the Bash probe, and any post-remediation
  re-check still probes live.

## [0.7.1] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.7.0] - 2026-09-23

### Changed

- `playwright` answers visual questions (layout, overlap, color, a chart against its data) by
  reading the screenshot file itself with one specific question, since the snapshot YAML carries
  no layout, and shares the file path as evidence rather than retyping what it shows.

## [0.6.13]

### Changed

- The four update.sh copies (boris, skill-authoring, playwright, firecrawl) now share one idiom: a single tr call strips quotes and carriage returns from metadata fields, require_tool no longer carries a redundant return, and the firecrawl sha fetch uses the same short-circuit shape as its siblings. The two test suites drop an unread fixture variable.

## [0.6.12]

### Changed

- The markdown-format hook uses the shared hook-utils git-tree and dirname helpers instead of local copies, its suite and the powershell-format suite route repeated invocations through shared runners, and the mcp-tools discover, mutation-testing suppression-lint, and playwright update scripts fold duplicated blocks into helpers, with identical output.

## [0.6.11]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.10]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Eleven surfaces were rewritten: this changelog, `skills/playwright/actions/update.md`, and nine `skills/playwright/reference/` documents. Wording only, with no change to any command, flag, selector, or recipe. Four headings lost a dashed separator and so changed anchor (`## Video basics`, `## Video hero scripts (via run-code)`, `## Advanced mocking via run-code`, and `## Raw mode: pipe into jq, diff, and similar`); nothing in the repository linked to any of them. Em dashes inside fenced examples are left alone, because there they are sample output rather than this repository's prose. The released sections corrected in place are 0.6.5, 0.6.2, 0.6.0, 0.5.0, 0.4.0, and 0.3.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/playwright/actions/` and `skills/playwright/reference/` trees. The vendored upstream tree stays excluded, because it is reference material rather than this repository's own writing.

## [0.6.9]

### Changed

- **playwright:** the description names intent categories instead of ten quoted phrases;
  `reference/tracing-and-video.md` replaces the six-step capture checklist with the two mechanics
  the flow does not make obvious and gives the frame-size measurements a dated verification record
  with a recheck trigger; `reference/windows-quirks.md` drops the section rebutting third-party
  speculation about the Unix-socket daemon, with the socket-error recovery kept on the `kill-all`
  line in `reference/sessions.md`; the login examples in `reference/storage-and-auth.md`,
  `reference/running-code.md`, and `reference/test-generation.md` read the password from
  `E2E_TEST_PASSWORD` instead of a literal, matching the file's own security invariant.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.6.8]

### Changed

- **Synced `@playwright/cli` vendor baseline to 0.1.19.** Added distilled `recording-start` /
  `recording-stop` to `reference/commands.md` (record a user-driven browser flow as Playwright
  code). Corrected the trace output directory in `reference/tracing-and-video.md` to
  `.playwright-cli/traces/`. Upstream: [playwright-cli v0.1.19](https://github.com/microsoft/playwright-cli/releases/tag/v0.1.19).

## [0.6.7]

### Changed

- **`setup`: normalized the probe-don't-recite directive and repaired residual grammar defects.**
  The directive had fractured under the same per-plugin de-slop campaign;
  `docs/PLUGIN-PHILOSOPHY.md` now owns the rule under a `runtime-grounded` clause, and the eighteen
  sites that campaign fractured carry one wording. Twenty setup skills assert the rule; the other
  two, `context-usage` and `rate-limits`, state it about their own scripts in their own words
  and are left for a separate pass, so the fleet is not yet down to a single form. Whole-repo
  extract-ssot sweep.

## [0.6.6]

### Changed

- **Authoring-doctrine pass over `skills/playwright/reference/test-generation.md`, `skills/playwright/reference/tracing-and-video.md`.** Fixed pointers and cross-references that did not resolve. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.6.5]

### Changed

- **Unsourced "27K vs 114K / roughly 4x" token figure removed** from README and the skill description/body. The number is not in upstream `@playwright/cli`'s docs (checked 2026-08-26), matching this changelog's 0.5.0 precedent of dropping unsourced performance figures. The qualitative claim (artifacts on disk, only paths in context) stands. From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.6.4]

### Changed

- **Three reference pointers front-load their subject.** `storage-and-auth.md` closed on a bare
  `See [running-code.md]` with no leading term and no statement of what the reader gets, and two
  pointers in `commands.md` opened on the routing verb rather than the term a reader matches on.
  Docs-hygiene sweep, L7-write-for-agents.

## [0.6.3]

### Changed

- **Instruction-surface de-slop (#2891, playwright cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Vendored `skills/playwright/vendor/SKILL.md` is left
  untouched: it is detector-excluded upstream baseline, not a rewrite target.

## [0.6.2]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.6.1]

### Changed

- Synced vendored `@playwright/cli` baseline metadata to upstream v0.1.18 via
  `skills/playwright/scripts/update.sh --apply`. Upstream skill content is
  byte-identical to v0.1.17; no distilled `reference/*.md` integration required.

## [0.6.0]

### Fixed

- **`setup`'s pointer to the Windows-quirks reference names the skill that owns it**
  (`skills/playwright/reference/windows-quirks.md`). Written bare, it read as a file under `setup/`.

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.0]

### Added

- `reference/tracing-and-video.md` gains a **Frame size (two levers, not one)**
  section documenting `playwright-cli video-start --size "<W>x<H>"`, which the
  skill had never mentioned. Video frame size is derived from the viewport at
  browser-context creation and fitted into an 800×800 box, so the previously
  canonical bare `video-start demo.webm` recorded at 800×450 regardless of
  viewport intent, and `resize` afterwards did not change it. A correct
  recording needs two matched levers: `PLAYWRIGHT_MCP_VIEWPORT_SIZE` prefixed
  on `open` for what the page renders at, and `--size` for the output frame.
  The section tabulates the measured outcome of each partial combination.
  Also notes that the config file's `saveVideo` block is whole-session
  auto-save, a different mechanism from on-demand `video-start`.

### Changed

- The canonical video example now carries both size levers, with a neutral
  illustrative resolution, and the capture checklist points at the new section.
- `SKILL.md`'s "Defaults (accept, don't override)" section gains an explicit
  video-recording exception. The `1280×720` viewport row stays, because it is
  the correct CLI default, and so does the "don't put `PLAYWRIGHT_MCP_*` in
  project settings" posture. What was missing was the documented carve-out that
  video needs a per-command viewport prefix on `open`. Skill frontmatter is
  untouched.

### Fixed

- "Known costs" no longer claims "1280×720 WebM is ~5 MB/minute". The CLI never
  emits 1280×720 by default, and the figure was unsourced. It appears in no
  upstream or official Playwright documentation. Replaced with a qualitative
  statement that size scales with frame area and on-screen motion, rather than
  re-anchoring an invented number to a different resolution.

## [0.4.0]

### Added

- Synced vendored upstream baseline from `@playwright/cli@0.1.13` to `0.1.17`
  and folded the genuine new commands/flags into the distilled reference
  files: `find` (context-search a snapshot without capturing it all),
  `--hires` screenshots, `--mobile`/`--device=` emulation, and Windows
  `&`-in-URL shell-escaping guidance, all in `reference/commands.md`;
  `video-show-actions`/`video-hide-actions` auto-annotated video overlays in
  `reference/tracing-and-video.md`; and a distilled summary of the (now-merged)
  spec-driven plan/generate/heal workflow in `reference/test-generation.md`.
  That summary is self-contained rather than pointing normal use at `vendor/`,
  which this skill's own SKILL.md reserves for drift-detection reading only.

## [0.3.2]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. The vendored Apache-2.0 upstream license reference (shipped
  in-plugin) is unchanged. No behavior change.

## [0.3.1]

### Changed

- Artifact-naming example in the tracing/video reference drops the tracker-shaped
  `issue-123` filename token and the hardcoded `docs/evidence/` directory for
  agnostic `<artifact-dir>/<descriptive-name>` placeholders, so the destination
  comes from the consumer's own project conventions rather than presuming
  GitHub-integer issue numbering and a mandated evidence-directory layout.

## [0.3.0]

### Added

- **Uniform-contract `setup` skill** (fleet conformance wave). `/playwright:setup check` reads
  the main skill and its `reference/` files as the single source of truth and probes the
  `playwright-cli` binary and browser resolvability (surfacing the `install-browser` step and
  sandbox-egress caveat from the plugin's own docs). `apply` is guidance-and-verify with
  exactly one write path: the explicitly invoked `apply install-cli`, which runs the global
  `npm install -g @playwright/cli` (stated before running) and re-probes the binary
  afterward. It points at `/playwright:playwright update` for the vendored-baseline flow
  rather than wrapping it.

## [0.2.1]

### Added

- This changelog (fleet conformance wave: every versioned plugin ships a
  Keep-a-Changelog file).

## [0.2.0]

First versioned release covered by this changelog; see the git history of
`plugins/playwright/` for earlier changes.
