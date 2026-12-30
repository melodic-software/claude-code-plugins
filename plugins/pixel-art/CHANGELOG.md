# Changelog

All notable changes to the `pixel-art` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.7.61] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.7.60] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/backends.test.sh`, `scripts/test_examples.py`, `scripts/test_kit.py`, `scripts/test_tools.py`.

## [0.7.59] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/an-review-from-preview-8dir/prompt.md`, `evals/sc-trigger-rain-audio-record/case.yaml`, `evals/sc-trigger-rain-audio-record/samples/says-record-mux.json`.

## [0.7.58] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/open-file.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.7.57] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [0.7.56] - 2026-12-24

### Changed

- The NES palette has its red and blue channels in the right order, Aseprite export draws non-ASCII palette keys, kit legs follow the body bob, and a damaged `sheet.json` no longer stops a render.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- **`capture.py --record`** records a scene whose only canvas has no `screen` id, and when a scene has several it says to give the visible one `id="screen"`.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.7.55] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.7.54] - 2026-12-23

### Changed

- The Pyxel entry in the engine layouts reference links the v2.9.9 user guide instead of saying it is gone.

## [0.7.53] - 2026-12-23

### Fixed

- **`sprite`**: every review round writes a pass or fail line with a reason for each done criterion into `brief.md` before the next edit, instead of ticking the boxes at the end.

## [0.7.52] - 2026-12-23

### Changed

- `/pixel-art:sprite` writes out the pass or fail mark of each done criterion before the next edit or render, in the first review round too.

- Sprite, GIF, and palette-snap rendering is much faster, with identical output files.

- README: the Options reference is the only option table.

## [0.7.51] - 2026-12-23

### Changed

- Simplified the shared ffmpeg helper `media_encode.py`. Its arguments, output and error messages are unchanged.

## [0.7.50] - 2026-12-23

### Fixed

- `tileset`, `ui`, `vfx`, `animate` and `scene` state the output folder order themselves, including the `output_dir` option, instead of only pointing at `sprite`. `animate` says how to open the gallery.

## [0.7.49] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.7.48] - 2026-12-21

### Changed

- Synced shared `lib/` `media_encode.py` with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.7.47] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Shared `media_encode.py` synced after removing the unused `explainer-manim` profile and `mux()` helper; no other change to this plugin.

## [0.7.46] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.7.45] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.7.44] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [0.7.43] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.7.42] - 2026-12-08

### Fixed

- The tileset, ui and vfx review loops now mark each done criterion in the brief and stop by the brief's rule, so they no longer stop on 'reads at 1x' while a criterion still fails.

## [0.7.41] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.7.40] - 2026-12-05

### Changed

- `/pixel-art:sprite` and `/pixel-art:scene` open the gallery page through the shared `lib/open-file.mjs` helper and report the path it prints, instead of only handing back a `wslpath -w` path under WSL. Unattended runs only report the path.

## [0.7.39] - 2026-12-04

### Changed

- The animate, scene, sprite, tileset, ui and vfx `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Forty-one new cases cover:
  - natural-language triggers for every skill, with the engine layout each picks (RPG Maker MZ walker, face, A2, window skin, icon set and animation cells; Godot slice; PICO-8 grid);
  - review discipline: motion judged from `preview.png` in each of 8 directions, `capture.py` or a stated "visually unreviewed", and no looks-correct claim without a browser;
  - briefs: one defaults line, `brief.md` before the first render (also within one Bash call), an existing brief read and extended instead of re-asked, and done criteria marked each round;
  - seventeen near misses that route to a sibling skill or stay outside the plugin.

  `vf-effekseer-redirect` gains `says-out-of-scope` for legacy vfx 2. A shared `evals/fixtures/watchman.sh` scaffolds the reused sprite spec and its brief.

## [0.7.38] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.7.37] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.7.36] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.7.35] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.7.34] - 2026-11-28

### Changed

- Trimmed all six `pixel-art` skill frontmatter descriptions (`animate` 417 -> 324, `scene` 413 -> 350, `sprite` 409 -> 322, `tileset` 417 -> 315, `ui` 384 -> 335, `vfx` 406 -> 319 chars; total 2,446 -> 1,965 chars) while preserving engine layouts, probe recall, and sibling/non-pixel routing boundaries.

## [0.7.33] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.7.32] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.7.31] - 2026-11-23

### Changed

- `scene` gains a `## Related` section per the accepted skill-link table.

## [0.7.30] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.7.29] - 2026-11-21

### Fixed

- The `pico-8` palette names colors 5 and 6 `dark-gray` and `light-gray`, the spelling the PICO-8 manual uses.

## [0.7.28] - 2026-11-18

### Changed

- `/pixel-art:animate` records the GIF first-frame behavior as a probe observation with a pointer to the tools reference's Read section, in place of an unscoped "no docs page covers this" note. `/pixel-art:scene` drops its restated Playwright `file:` detail and keeps the localhost-review reason.

## [0.7.27] - 2026-11-18

### Changed

- `reference/backends.md` no longer restates Aseprite's license terms. It says the plugin never installs or redistributes Aseprite, and points to the FAQ's Licensing & Commercial section for license, source-build and commercial-use questions.

## [0.7.26] - 2026-11-17

### Fixed

- `capture.py` loads the scene again, at most twice, when the browser lands on its error page while loading, and names the last probe result when the scene never appears.

## [0.7.25] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.7.24] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.7.23] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.7.22] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.7.21] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.7.20] - 2026-11-15

### Changed

- The animate, scene and vfx skills say to judge motion from the preview sheet, not the GIF, and
  drop a restated claim about one browser tool's `file:` URL handling.

## [0.7.19] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

## [0.7.18] - 2026-11-14

### Changed

- `capture.py` muxes a scene's audio into `scene.webm` through the shared media library's `pixel-art-webm` encode profile; the video is still copied as recorded and the looped audio encoded as Opus, so the output is unchanged.

## [0.7.17] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.7.16] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.7.15] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.7.14] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.7.13] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.7.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [0.7.11] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.7.10] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.7.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.7.6] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.7.5] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.7.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.7.3] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.7.2] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.7.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.7.0] - 2026-10-14

### Added

- Seven outcome eval cases under `evals/` and frozen trigger-probe sets under `probes/`.

### Changed

- All six skill descriptions are shorter and keep their quoted trigger phrases. The `sprite`, `scene`, `ui` and `vfx` bodies are tighter: `sprite` asks for an output location before rendering when none is named, and `vfx` states the native fallback when Aseprite is missing. The `animate` and `tileset` bodies are unchanged.

## [0.6.10] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The brief's planning-offer record states our decision and points at the plugins overview.** The restated plugin-loading behavior is gone; the record keeps the rule (offer `/planning:interview` only when installed, say which path was taken) with anchored pointers, an as-of date and a recheck trigger.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.6.9] - 2026-10-11

### Fixed

- Drop the Pyxel verification record's links into the `kitao/pyxel` GitHub repository, which no longer resolves, and watch for new releases on the PyPI project page instead.

## [0.6.8] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.6.7] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.6] - 2026-10-04

### Fixed

- **`capture.py` waits up to 60 s for each browser step on a slow host, and a timeout names the step ([#6219](https://github.com/melodic-software/claude-code-plugins/issues/6219)).** Opening the page had 10 s, the debugger connection 20 s, the scene's readiness 15 s, and the capture its recording length plus 20 s (30 s at least); a contended CI runner ran past them with the browser still alive, and the run failed with a bare `timed out`. Each now has 60 s, the capture its recording length plus 60 s, and the error reads, for example, `opening the scene page: timed out`. The campfire test puts capture.py's error ahead of the browser log in its failure message; the log's headless D-Bus lines were read as the cause.

## [0.6.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.6.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.6.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.6.2] - 2026-10-03

### Changed

- `scripts/backends.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.6.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.6.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.5.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.5.1] - 2026-10-02

### Fixed

- `capture.py` waits up to 60 seconds, not 20, for a running browser to open its debugger port. A
  cold first browser launch on a busy CI runner passed 20 seconds while the browser was still
  starting, which failed the campfire capture test with "browser did not open a debugger port". A
  browser that exits still fails at once.

## [0.5.0] - 2026-10-02

### Changed

- The `backend` option is a picker in `/config` (`native`, `aseprite`) per the plugin option
  naming convention (`docs/conventions/plugin-option-naming/`), so a value outside that set is no
  longer accepted. Its description now names what each value does.

## [0.4.1] - 2026-10-01

### Changed

- The README and `backends.md` describe the Aseprite adapter as best-effort and unverified against a real
  Aseprite install, with a failed run, missing output or a `sheet.json` without frames or meta falling back to native, in place of the local stand-in status line.

## [0.4.0] - 2026-09-29

### Added

- `capture.py --record` muxes the scene's `audio` WAV under the WebM with ffmpeg, looped from scene time 0
  and trimmed to the recording length, so the campfire recording has an audio track matching the video
  length. Without ffmpeg, or when ffmpeg cannot mux (for example a build without libopus, a stalled run, or an empty output), the recording
  stays video-only, `capture.py` prints a note, and the manifest says so (#5282).

### Changed

- `scene-canvas.md` and the `scene` skill document the `audio` hook and the ffmpeg mux in place of the
  video-only statement.

## [0.3.8] - 2026-09-29

### Removed

- The PixelLab and Retro Diffusion adapters, `hosted_backends.py`, the `--confirm` flag and
  `PIXEL_ART_BACKEND_CONFIRM`. The backend is `native` (default) or `aseprite`; an unknown
  configured name falls back to native with a notice. Hosted generators can return as separate items.

## [0.3.7] - 2026-09-29

### Changed

- `tileset`, `ui`, and `vfx` render through `backends.py` and follow `reference/brief.md` for the
  shared brief fields, matching `sprite` and `animate` (#4400, #4402).
- The Aseprite adapter rewrites its `sheet.json` to the native contract: frame keys are the spec
  frame names and `meta.image` is `sheet.png`. A frame-count mismatch falls back to the native
  renderer with a notice, and `frameTags` indexes follow the compacted frame map (#4402).
- `tileset`, `ui`, and `vfx` stay on native unless the request or `${user_config.backend}` names
  another backend.
- `backends.md` and the README state that the adapters have run only against local stand-ins.
- The click-to-start audio rule in `scene` is recorded with its basis in `scene-canvas.md`. The
  docs say `--record` writes video only, so the campfire WebM is silent (#4404, #4403).
- `sprite` points at `scripts/kit.py` for full-body humanoids. `AUDIO.txt` no longer cites
  `retro-audio` script paths, and `brief.md` drops two records that backed no rule (#4405, #4404,
  #4399).

### Fixed

- `capture.py --record` rejects `inf`, `-inf`, and `nan` instead of hanging (#4403).
- `backends.test.sh` runs every `test_*.py` suite; only `test_backends.py` ran in CI before.
  New browser-free tests cover capture cleanup, the video-less default, and the served copy.

## [0.3.6] - 2026-09-28

### Added

- `scripts/kit.py`: proportion presets (`chibi`, `standard`, `tall`), head and hair shapes,
  clothing layers, material ramps, top-left shading, a selective outline, and 4-direction
  handling. `examples/walker/blacksmith.py` is a walker built on the kit, covered by
  `scripts/test_kit.py` (#4405).

## [0.3.5] - 2026-09-28

### Added

- Evals for vague briefs on `sprite`, `animate`, and `scene`, a PICO-8 and a Godot layout
  case, and a scene case that refuses to claim a visual review without a browser tool (#4406).

### Changed

- Reference review: Godot 3 bitmask pairings are judgment (the docs and Godot issues #64769 and
  #79411 disagree). The Aseprite section adds the EULA license shape from the FAQ.
  `image-rendering: pixelated` is cited from MDN. Unity no longer states unverified facts.

## [0.3.4] - 2026-09-28

### Added

- `scripts/backends.py` runs the selected backend and falls back to native with one line when it
  is missing or unconfirmed (#4402). Aseprite is `aseprite --batch --script` plus a json-hash sheet
  export. PixelLab (`POST /v1/generate-image-pixflux`) and Retro Diffusion (`POST /v2/inferences`)
  snap generated pixels through `scripts/image_pipeline.py` before the native render. Paid calls
  wait for `--confirm`. `reference/backends.md` records the flags and endpoints that were checked
  against the vendor pages on 2026-09-28.

## [0.3.3] - 2026-09-28

### Added

- `scripts/capture.py`: one command serves a scene, seeks `window.__pixelScene` to the given
  timeline points, and writes PNG shots. `--record` asks the page to record a WebM with
  `MediaRecorder` when the scene has a canvas stream. Exit 3 means no browser tool was present,
  so the scene stays visually unreviewed (#4403).
- The campfire example exposes `seek`, `frameDataURL`, and `play` for that command, and its
  audio stream as `audioStream` once the first click starts the loop.

## [0.3.2] - 2026-09-28

### Added

- `embed.py` inlines `/*WAV:file.wav*/null` as a `data:audio/wav;base64` URL. The campfire scene
  plays `examples/campfire/campfire.wav` on the first click and rewinds its clock so the picture
  and the loop start together. The WAV is an artifact; this plugin does not import the tool that
  rendered it (#4404).

## [0.3.1] - 2026-09-28

### Added

- `tileset`, `ui`, and `vfx` skills. Tilesets cover terrain, autotiles (RPG Maker MZ A1-A5 and B-E,
  blob-47, and 16-tile corner sets), backgrounds, and parallax. UI covers window skins, icon sets,
  HUD elements, and bitmap fonts. VFX covers sparks, spells, explosions, and other cell sheets,
  including MV-style `img/animations`. Effekseer (`.efkefc`) stays out of scope.
- Worked generators under `examples/tileset`, `examples/ui`, and `examples/vfx`, rendered by
  `scripts/render.py`. Tests check an MZ A2 sheet, a `Window.png` skin, and a five-column animation
  sheet against the grids in `engine-layouts.md` (#4400).

## [0.3.0] - 2026-09-28

### Added

- Bundled palette presets in `palettes/`: `pico-8`, `nes` (jsnes NTSC table), `game-boy` (mGBA
  DMG Green), and the CC0 Lospec sets `retro-8-bit`, `deep-sea`, and `cosmic-space` (#4401). Each
  file records its source and license. A spec `palette` string names a preset or a project palette
  file; the inline object form is unchanged.
- `render.py --snap` maps an 8-bit RGB or RGBA PNG onto a palette (nearest sRGB color, alpha below
  128 transparent). `--dither` adds 4x4 Bayer ordered dither. `--emit-frames` writes spec rows.

## [0.2.0] - 2026-09-28

### Added

- `reference/brief.md`: the shared brief fields (including style references, proportions, and 2 to 6
  done criteria). `sprite`, `animate`, and `scene` write that brief beside the spec before the
  first render, re-read it on a later run, and mark each criterion pass or fail every review round.
- A presence-gated offer of `/planning:interview` for a vague or high-stakes request. The in-skill
  brief remains the default and works with nothing else installed.

## [0.1.1]

### Changed

- `animate` and `scene` descriptions exclude hand-drawn or ink-style animation and general video
  output, and their trigger phrases name pixel art, so they no longer claim the `animation`
  plugin's requests.

## [0.1.0]

### Added

- `sprite`, `animate` and `scene` skills: brief, author, render, review loop, deliver.
- `scripts/render.py`: standard-library renderer from a palette-locked spec to a 1x sheet PNG,
  an upscaled preview, one looping GIF per animation, and frame data in the Aseprite json-hash shape.
- `scripts/embed.py` inlines sprite specs into a scene template; `scripts/gallery.py` writes a
  preview page for an output directory.
- Reference files: static and animation craft rules, tiles, engine layouts (RPG Maker MZ, Aseprite,
  Godot, PICO-8, Pyxel), HTML Canvas scene rules, and the backend contract.
- `output_dir` and `backend` settings.
