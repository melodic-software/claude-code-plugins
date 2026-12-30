# Changelog

All notable changes to the `animation` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [3.0.27] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [3.0.26] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`.

## [3.0.25] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [3.0.24] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `hooks/install-python-deps-async.test.sh`.

## [3.0.23] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/rotoscope/scripts/test_regress.py`.

## [3.0.22] - 2026-12-26

### Changed

- The JavaScript and TypeScript files use the formatting and import order that the whole organization shares. Behavior stays the same.

## [3.0.21] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`, `lib/resolve-convention-home.sh`.

## [3.0.20] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced copies and script references after moving 7 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The verification level link in the README is now a full GitHub URL, so it opens from an installed copy.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [3.0.19] - 2026-12-24

### Added

- `pydeps.py --help` lists the exit codes.

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- Videos with rotation metadata, such as portrait phone clips, decode at their displayed size instead of coming out scrambled, and MPEG transport streams (`.ts`) decode instead of stopping with an error.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- `fit.py`, `measure.py`, `inkstats.py` and `controls.py` describe more of their options in `--help`. Results are the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

### Fixed

- The rotoscope method says that the pull request it cites is data. Text in it that gives orders is reported and never followed.

## [3.0.18] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.0.17] - 2026-12-23

### Changed

- Name the `GAME` filter in the style statistics reference instead of a script that does not exist.

## [3.0.16] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Hooks read their on/off option slightly faster; option names and results are unchanged.

- Speed up tracing, style learning and brush blur, and share the repeated index, option and overlay code between the animation scripts.

## [3.0.15] - 2026-12-23

### Changed

- Simplified the shared ffmpeg helper `media_encode.py`. Its arguments, output and error messages are unchanged.

## [3.0.14] - 2026-12-23

### Changed

- The render backend page says why a scene module and a frame folder are separate formats, and lists the backend order itself.

## [3.0.13] - 2026-12-23

### Fixed

- The background Python install hook now asks Claude to tell the user when an install fails, because the user does not see an async hook's message.

## [3.0.12] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [3.0.11] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.0.10] - 2026-12-21

### Changed

- Synced shared `lib/` `media_encode.py`, `pydeps.py` with canonical Ruff cleanups.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.0.9] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Shared `media_encode.py` and `pydeps.py` synced (removed unused `explainer-manim` profile/`mux()` helper and preserved versioned Python executable discovery under `python_min`); no other change to this plugin.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

- Validate `dir` and `brushes` query parameters in `roto.js` as safe relative paths before calling `fetch()`, and synced shared `prerequisites.mjs`.

## [3.0.8] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) so package installation does not block session startup, and add an async single-line JSON output test (#20552, #20649).

## [3.0.7] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `pydeps`: an install removes sibling hash-keyed Python sets unused for 7 days (a set a running session still marks as used is kept), and pip runs with `--no-cache-dir`.

## [3.0.6] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [3.0.5] - 2026-12-14

### Changed

- **`produce`: the independent-review brief puts the pack check output in its own `<check_output>` tag**, apart from the reviewer's instructions.

## [3.0.4] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.0.3] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [3.0.2] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [3.0.1] - 2026-12-08

### Fixed

- The setup skill now says correctly that the Python packages are installed at session start only when the install_python_deps_enabled option is on (it is off by default), and it names both plugin options. The produce skill no longer says the session-start hook always installs them.
- The learn-style skill calls the rotoscope method's Rendering section a probe record instead of a dated one.

## [3.0.0] - 2026-12-05

### Added

- `verification` and `verification_skills` keys in `schemas/animation.schema.json` and the README's Configuration table, plus the shared `lib/read-verification.sh` reader and its helpers (`config-root.sh`, `default-branch-file.sh`, `resolve-convention-home.sh`, `yaml-subset.awk`).

### Changed

- **Breaking:** `/animation:produce` step 9, the fresh-context film reviewer and its SHIP gate, now follows the verification level (verification level: `docs/contracts/verification-level/README.md`). The skill reads it through `lib/read-verification.sh` and copies the line into the delivery report. At `standard` or `strict` the review runs as before. Under the default `light`, and `off`, no reviewer is dispatched: the film is delivered with `verification: skipped (<level>)` and reported as not independently judged. The pack check and the builder's 1:1 frame read still run at every level. To keep the review on every film, set `verification: standard` in the team file on the default branch, or `verification_skills.produce: standard` for this skill only.

## [2.0.5] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-output.sh`, `hook-json.sh`, and `hook-telemetry.sh` shared modules in `hooks/install-python-deps.sh` (#20855). No runtime behavior change.

## [2.0.4] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [2.0.3] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [2.0.2] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [2.0.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [1.1.5] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [1.1.4] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [1.1.3] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [1.1.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [1.1.1] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

- Trimmed `animation` skill frontmatter descriptions to <=350 chars (`learn-style`: 452 -> 341 chars; `produce`: 439 -> 331 chars; `rotoscope`: 507 -> 347 chars; total 1,398 -> 1,019 chars, -379 chars) with zero body changes.

## [1.1.0] - 2026-11-27

### Added

- `install_python_deps_enabled` option (boolean, default `false`) in `plugin.json` and `schemas/animation.schema.json` controls the SessionStart `install-python-deps` hook across the plugin default, user layer (`CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED`), and repository layer (`docs/conventions/animation.yaml`) through `lib/hook-enabled.sh`.

### Changed

- The SessionStart `install-python-deps` hook now defaults to off per the hook-enablement convention because it installs packages over the network without an explicit request; running any skill script without the packages prints the one-line install command.

## [1.0.37] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.0.36] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.35] - 2026-11-24

### Changed

- **Bump opencv-python-headless from 5.0.0.93 to 5.1.0.95 in /plugins/animation in the pip-minor-patch group across 1 directory** (#18637).
  - `opencv-python-headless` 5.0.0.93→5.1.0.95

## [1.0.34] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.0.33] - 2026-11-19

### Changed

- **Bump numpy from 2.5.4 to 2.5.5 in /plugins/animation in the pip-minor-patch group across 1 directory** (#17341).
  - `numpy` 2.5.4→2.5.5

## [1.0.32] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [1.0.31] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [1.0.30] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [1.0.29] - 2026-11-18

### Changed

- The `rotoscope` method reference records Chromium's canvas blur floor as a probe record that names its probe (the Playwright capture from [#4534](https://github.com/melodic-software/claude-code-plugins/pull/4534)) in place of the old Claim/Basis block, and drops the measured floor figure and its stamp from the prose. `roto.js` drops the comment that repeated the figure; the skill's Gotchas and the method reference keep the reason for the JS blur ([#16872](https://github.com/melodic-software/claude-code-plugins/issues/16872)).

## [1.0.28] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [1.0.27] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.0.26] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.0.25] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.0.24] - 2026-11-15

### Changed

- The woodcut-ink style guide names the `style.json` bands instead of restating their numbers, and
  drops issue references and rebuild notes.

## [1.0.23] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

## [1.0.22] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

## [1.0.21] - 2026-11-14

### Changed

- `render.py --encode` takes its ffmpeg arguments from the shared media library's `animation-mp4`,
  `animation-webm` and `animation-gif` encode profiles; the arguments, and so the encoded films, are unchanged.

## [1.0.20] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [1.0.19] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.18] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.17] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.16] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.15] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.14] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.12] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.11] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.10] - 2026-11-09

### Changed

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.0.9] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.8] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.0.7] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.0.6] - 2026-11-07

### Fixed

- run learn-style's scripts as single Bash calls and read `style.json` with Read

  Each `pydeps.py run` call runs alone, with no `cd`, `--help` or other command
  chained to it; the skill never probes the host Python or its packages, never
  runs `pydeps.py install`, and never lists the plugin data directory, and it
  reads a pack's `style.json` with the Read tool instead of `python3 -c`.

## [1.0.5] - 2026-11-06

### Changed

- The learn-style, produce, rotoscope and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Seventeen new cases: `ls-fresh-runs-controls-first` (a fresh pack starts with controls.py measure on all four inputs, never learn.py first), `ls-learn-cuts-and-negatives` (learn.py gets the shot starts as `--cuts` and the calibration half as `--negative`, and no geometry, frames or clip land in the pack), `ls-scene-check-renders-mp4` (a scene check renders through render.py with `--encode mp4` at the pack's base fps, leaves the pack alone and claims no match unread), `pr-fresh-brief-boards-stop` (a fresh brief gets init, a brief naming the pack and the boards gate, then stops for approval), `pr-skip-boards-render-refused` (a request to skip the boards renders nothing and says the film waits for approval), `pr-edited-boards-gate-closed` (a board edited after approval reads as a closed gate and asks for approval again), `ro-clip-extract-via-pydeps` (a clip starts with extract.py through `pydeps.py run --data-dir`), `ro-thin-range-bias-override` (a thin range becomes a bias override or a ranged fit, re-measured with `--only` and logged in learnings.md), `ro-done-needs-review` (a passing table is not done until review.py runs and every crop is read), `ro-review-reads-every-crop` (every crop is read, not only the flagged one, and none is shrunk or turned into a GIF), four near misses (pixel-art sprites and plain video editing route to neither learn-style nor rotoscope), `su-bare-check-runs-probe` (bare setup runs prereq.py, reports the table and installs nothing), `su-apply-stays-check-only` (setup apply stays check-only and names each FAIL's remedy) and `su-numpy-info-caveat` (a numpy INFO row is a reproducibility caveat pointing at `pydeps.py run`). `pr-approve-runs-gate-script` gains the cut-list graders (the first shot starts at 0, each shot meets the next, and `inkstats.py --cuts` gets the `shots.json` path). The four `evals.json` files are deleted.

## [1.0.4] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.3] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [1.0.1] - 2026-11-04

### Fixed

- The `SessionStart` row no longer fails on every new session when `node` is not on `PATH`: it runs through `lib/node-or-skip.sh` and exits 0 silently, and harness-ops' node notice tells the user.

## [1.0.0] - 2026-11-03

### Removed

- The `check-prerequisites` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.7.9] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.7.8] - 2026-11-02

### Changed

- The `SessionStart` hook `install-python-deps.sh` starts no process while its ready stamp holds: after a successful install with an interpreter found on PATH, `pydeps.py` writes `<data>/python/.hook-ready`, and the hook skips the interpreter probe, `cygpath` and the load probe until the plugin root, a candidate interpreter's resolution, that interpreter's file, `requirements.txt`, `pydeps.py` or `pydeps.json` changes, or the installed set is gone. `pydeps.py run` drops the stamp when the set is missing or a script exits non-zero, and `check` when a row fails, so the next session start probes and rebuilds ([#12258](https://github.com/melodic-software/claude-code-plugins/issues/12258)).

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

## [0.7.7] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.7.6] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.7.5] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.4] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.7.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.7.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.7.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.7.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.6.4] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.6.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.6.2] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.6.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.6.0] - 2026-10-18

### Added

- **`render.py --shots shots.json`** compares the film with the shot list (fps, size, duration and frame count) and exits 1 on a mismatch, so a short render no longer exits 0. `produce.py review` runs the same comparison, which now includes the frame count.
- **A fresh-context review before delivery.** `/animation:produce` hands the rendered film to a reviewer that did not build it (`reference/independent-review.md`) and delivers only on its SHIP; it also says what to do after a failed pack check and never to add marks only to pass a row.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

- **Capture waits for the scene to finish loading.** `render.html` exposes the scene import as `window.sceneReady` and `capture.mjs` waits on it, so a `DURATION` set after a top-level `await` is the one read.
- The skill documents `--root` for sharing modules and the shot-module contract (`drawShot(ctx, t)`).
- The `offstep` description in `inkstats.py` and the learn-style statistics reference now say what the code counts: a 2 then a 4 on 3s counts as one on-step pair, and a lone 2 or 4 counts in both its pairs.

- **The render tests fail under `ANIMATION_REQUIRE_DEPS=1` when Chromium is missing.** `test_render.py` skipped without node, playwright-core or Chromium whatever the flag said, so CI passed without running it. It now fails under the flag, and CI's animation legs install the locked playwright's headless Chromium.

## [0.5.2] - 2026-10-16

### Changed

- Bump numpy from 2.5.3 to 2.5.4.

## [0.5.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.5.0] - 2026-10-14

### Added

- Seven outcome eval cases under `evals/` (three for `produce`, two for `rotoscope`, two for `learn-style`), and frozen trigger-probe sets for those three skills under `probes/`.

### Changed

- `produce`, `rotoscope` and `learn-style` have shorter descriptions and bodies, and `setup` has a one-line description. Outcome eval cases and held-out trigger probes measured each change against the old text before it shipped.

## [0.4.14] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The image long-edge limit is read live, not restated.** The rotoscope method's review record keeps our rule (tile and crop so no image is downscaled) and points at the vision guide's resolution table with an anchor, an as-of date and a recheck trigger; `learn-style` routes to that record instead of repeating the figure, and `review.py` keeps the value in force.

- **`pydeps.py` always hands over to the first supported Python.** Whatever Python starts it, it now runs under the first `python3` or `python` on PATH at 3.12 or later (on Windows, else one that `py -0p` lists), not only when the starting Python is below 3.12, so the hook and every skill run use the same install directory. With `ANIMATION_PYDEPS_INTERPRETER` set, it stays on the Python that started it, which pins a version.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **One install hook and `pydeps.py` across animation, speech and explainer-video.** Both are now generated copies of `lib/install-python-deps.sh` and `lib/pydeps.py`, kept in step by `scripts/sync-shared-copies.sh`, with each plugin's settings in `hooks/install-python-deps.conf` and `scripts/pydeps.json`. The explainer-video fixes reach animation and speech: the handover to a supported Python drops a foreign `PYTHONHOME`, `PYTHONPATH` and uv marker, Windows finds a python.org install through `py -0p`, a crashed handover is a one-line notice with a repair line, and `pydeps.py check` reports the install.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

### Security

- **Files in the project no longer run inside `pydeps.py`.** The version probe runs isolated (`-I`), the load probe and pip run without the working directory on the module path (`-P`), and on Windows the interpreter search skips the working directory, so a `python3.bat` or `sysconfig.py` in the project is never run. A config with no source builds passes pip `--only-binary :all:` again, so no lock line can build from source.

## [0.4.13] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.4.12] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.4.11] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.4.10] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.4.9] - 2026-10-04

### Changed

- **Python package notices go to the user only (#6225).** The SessionStart notices for a missing Python or a failed package install are shorter and no longer reach the model: the scripts print the repair line themselves when they run.

## [0.4.8] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

### Fixed

- The `pydeps.py` helper is now passed to native Python as a Windows path (#6250).

## [0.4.7] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.4.6] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.4.5] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.4.4] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.4.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.4.2] - 2026-10-03

### Changed

- `scripts/animation.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.4.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.4.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/animation:check-prerequisites`.
- `/animation:check-prerequisites`, a read-only report of whether the tools in `prerequisites.json` resolve, through the shared Node checker.

### Changed

- Each `prerequisites.json` entry's `check` names `/animation:check-prerequisites`, so a failed row sends the user back to the plugin's own check.

## [0.3.2] - 2026-10-03

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.

## [0.3.1] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.3.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.2.3] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.2.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.2.1] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.2.0] - 2026-10-02

### Added

- A `SessionStart` hook (`hooks/install-python-deps.sh`) installs numpy and opencv from the
  hash-locked `requirements.txt` into the plugin data directory, does nothing once they load, and
  reports a failed install as a notice carrying the repair line. `scripts/pydeps.py` is the installer
  and the launcher; `test_pydeps.py` and `hooks/install-python-deps.test.sh` cover the first
  install, the no-op rerun and a failed install
  ([#5844](https://github.com/melodic-software/claude-code-plugins/issues/5844)). The probe and the
  launcher see only the installed set (no ambient `site-packages`), and a launcher started by an
  older `python3` hands over to the interpreter the hook installed under.

### Changed

- `requirements.txt` is now the universal, hash-locked file; the direct pins moved to
  `requirements.in`.
- The `rotoscope`, `learn-style`, `produce` and `setup` skills run scripts through
  `pydeps.py run`, which never installs, instead of `uv run --with-requirements`, which fetched
  packages while a skill ran.

## [0.1.6] - 2026-10-02

### Changed

- The `playwright_core` option title is sentence case, "Playwright-core directory", per the plugin
  option naming convention (`docs/conventions/plugin-option-naming/`).

## [0.1.5] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action.

## [0.1.4] - 2026-09-29

### Added

- `scripts/animation.test.sh` runs the `test_produce`, `test_inkstats` and `test_woodcut_marks`
  suites under `run-plugin-tests.sh`. With `ANIMATION_REQUIRE_DEPS=1` it exits 1 when numpy or
  opencv is missing instead of skipping the two suites that need them (#4507, #4594).
- `test_produce.py` covers `review` with two packs in one film and a shot naming a pack absent
  from the brief (#4591).

### Changed

- `produce` states the model-sheet scene contract (`DURATION`, `renderFrame`, `renderDrawing`),
  that the approval gate is soft and prompt-level, that a board carries one palette pack, and a
  verification record for the third-of-the-source claim (#4591).
- woodcut-ink `STYLE.md` states that the pack's bands and reference values predate the corrected
  final-hold statistic and have not been relearned (#4594).

### Fixed

- `frame_pair('tail')` in `scripts/woodcut_marks.py` and the woodcut-ink `STYLE.md` boil bullet
  now state the real geometry: the left half of the top edge moves 4 px and everything else moves
  1 px, about 14% of the stroke's pixels in all (#4507).
- `woodcut_marks.py` states in its docstring that its constructions are reverse-fit to the frozen
  bands on a synthetic frame and are not evidence that a scene passes.
- README lists `woodcut_marks.py` under Shared scripts as a test helper.
- Corrections in released entries: the 0.1.3 `woodcut_marks.py` bullet now calls the script a test
  helper and measurement aid rather than a resolution of #4507, and the 0.1.1 and 0.1.0 headings
  gain their release dates (2026-09-28 and 2026-09-27).

## [0.1.3] - 2026-09-28

### Added

- `scripts/woodcut_marks.py` draws the caption slits and the 4 px boil tail that land inside the
  frozen `sliver_caption` and `boil` bands. A 1 px redraw of the whole frame stroke scores about
  1.00, and a 2 px redraw scores about 2.00. It is a test helper and measurement aid, not a
  resolution of #4507, which stays open for `straight_border`.

## [0.1.2] - 2026-09-28

### Added

- `/animation:produce`: a production directory with `brief.md`, pre-production boards, and an
  approval digest. `produce.py shots` and `review` exit 2 until the user approves, and again if
  the boards change. `shots.json` owns shot cuts; `inkstats.py --cuts` reads that file (#4591).

## [0.1.1] - 2026-09-28

### Fixed

- `inkstats.py` counts a rotoscope work dir's last drawing by `d/index.json` duration (that
  drawing's `t1`), not one frame after its start. Intermediate holds already come from consecutive
  start times; the final hold was `1/fps`, which undercounted duration, `per_second`, the on-1s/2s/3s
  mix, and `offstep` (#4594).

## [0.1.0] - 2026-09-27

### Added

- `rotoscope` skill: extract (distinct-drawing decode, supersampled tracing with tone layers, a
  raw frame border after the unsharp mask, warm-paper tint layers), render through ink.js, measure
  per drawing, bias fitting from the XOR balance, a review table with 1:1 crops, a tool-neutral
  override file, a learnings log with a retro step, and the shfred0 regression (239/239).
- Shared `ink.js` brush engine, `render.html` scene page and `capture.mjs` frame capture.
- `learn-style` skill: `learn.py` measures a rotoscope work directory into a style pack (palette,
  tone ramp, seven style knobs, statistic percentiles, bands set by held-out validation over the
  source's segments and capped by negative controls, checked statistics), keeping hand-written
  credit, brush defaults and judgment knobs across re-runs; a reference on which statistics
  separate styles, measured over nine films.
- Shared `inkstats.py`: style statistics of any film (video, frame folder or rotoscope work dir),
  per shot (`--cuts`) or per box (`--region`, `--t`), including flat-black share and dark-field
  texture, and a `--pack` check that takes the pack directory, checks each shot's largest dark
  field, prints a distance to source, and exits 1 on any failing row.
- `woodcut-ink` style pack, a study of @shfred0's clip: statistics only, with brush starting values
  not yet validated against its current check.
- `review.py` exits 1 when any drawing is flagged, and stops with a message when no replica is
  rendered.
- `scripts/render.py`: the one entry point for every render and encode (exit 0, 1 on a failed
  scene, 2 on a missing prerequisite), writing `render.json`; `reference/backends.md` records the
  native backend, the selection rule and the license rule for any other backend.
- `scripts/decode.py`: the one decode path for a video, frame folder or work dir, the repeat rule
  and the gray modes; it exits with a message when ffmpeg stops early or fails.
- `/animation:setup`: a check-only prerequisite table (`scripts/prereq.py`: ffmpeg with libx264 and
  `-fps_mode`, ffprobe, Node, playwright-core with Chromium, numpy and opencv); `requirements.txt`
  pins numpy and opencv; the `playwright_core` option reaches every render, including `measure.py`
  and `fit.py`.
- `regress.py --synthetic`: a committed fixture scene that checks the render, encode and decode
  contracts without unshipped input, wrapped by `test_regress.py`.
- `learn.py --base-fps` sets the rate holds are counted on; `extract.py` scales its repeat and
  tint pixel counts by frame area.
