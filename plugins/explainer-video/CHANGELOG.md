# Changelog

All notable changes to the `explainer-video` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.0.17] - 2026-12-30

### Changed

- Replace retired ADR 0107 links with direct references to `lib/redact.py`.

## [4.0.16] - 2026-12-28

### Changed

- Cap the `produce` Step 5 / Step 6 render-fix QC loop at max 2 retries (3 total render passes) before surfacing remaining frame defects to the caller.

## [4.0.15] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [4.0.14] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/read-verification.sh`.

## [4.0.13] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.sh`, `lib/resolve-convention-home.sh`.

## [4.0.12] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The storyboard contract is now in `reference/storyboard.md`. It was the docstring of `scripts/media_timeline.py`. The fields and rules are the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced copies and script references after moving 7 runtime reference docs from `docs/contracts/` to `lib/references/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

## [4.0.11] - 2026-12-24

### Added

- `pydeps.py --help` lists the exit codes.

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- `CLAUDE_CONFIG_DIR` is read the way Claude Code reads it: a leading `~` is not expanded, and a relative value is resolved against the working directory.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- Shared `claude_config_dir.py` synced where this plugin carries it ([#23639](https://github.com/melodic-software/claude-code-plugins/pull/23639)): the stated Python floor is 3.10, no longer 3.9.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- `stills.py --help` describes the upload limit and the head commit options. Rendering is the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.

## [4.0.10] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.0.9] - 2026-12-23

### Changed

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- Hooks read their on/off option slightly faster; option names and results are unchanged.

- The stills renderer now measures and captures frames with one shared set of render settings; its output is the same as before.

## [4.0.8] - 2026-12-23

### Changed

- Checking whether a list fits its frames opens fewer browser pages, and the video helpers share more code. Rendered frames and messages are unchanged.

## [4.0.7] - 2026-12-23

### Changed

- The docstring of the shared `media_size.py` no longer cites a repository decision record.
- The docstring of `media_timeline.py` states the storyboard fields and what the producer refuses, and `/explainer-video:produce` points there.
- The docstring of the shared `media_scan.py` names the three steps the scan runs before. Behavior is unchanged.

## [4.0.6] - 2026-12-23

### Fixed

- `produce`: the introduction says the fresh-context check of the frames runs at standard or strict verification, not on every render.

## [4.0.5] - 2026-12-23

### Fixed

- The background Python install hook now asks Claude to tell the user when an install fails, because the user does not see an async hook's message.

## [4.0.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [4.0.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.0.2] - 2026-12-21

### Changed

- Synced shared `lib/` `media_timeline.py` with canonical Ruff cleanups.

## [4.0.1] - 2026-12-21

### Changed

- Bump `playwright` pin to `1.66.1` in lockstep with `lib/media-render`.

- Synced shared `lib/` 9 shared Python helpers with canonical Ruff cleanups.

- Synced shared helpers (`exec-bash.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.0.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 2/2).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Standardize `/explainer-video:produce` on the Playwright HTML/SVG + `ffmpeg` 4K stills renderer (`scripts/stills.py`) for both topic and `storyboard.json` inputs, installing `playwright` and `greenlet` from hash-checked wheels only on Python 3.12 or later.

- Sync Ruff B (flake8-bugbear) fixes from
  `lib/media-render/media_timeline.py` and plugin scripts.

### Removed

- **Breaking:** retire the ManimCE renderer (`manim[typst]==0.21.0`, `scripts/render.py`, `scripts/narration.py`, `scripts/fixtures/defects.py`, `skills/produce/examples/pythagoras.*`, and the `explainer-manim` encode profile) and drop its 38 transitive dependencies and C/Cairo/Pango source-build exceptions.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [3.0.12] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Bump `playwright` from `1.65.3` to `1.66.0` in `lib/media-render` and `plugins/explainer-video` to keep the shared frame-capture lockfiles in lockstep.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- `hooks`: run the `SessionStart` `install-python-deps.sh` hook in the background (`"async": true`) so package installation does not block session startup, and add an async single-line JSON output test (#20552, #20649).

## [3.0.11] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [3.0.10] - 2026-12-19

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `pydeps`: an install removes sibling hash-keyed Python sets unused for 7 days (a set a running session still marks as used is kept), and pip runs with `--no-cache-dir`.

## [3.0.9] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [3.0.8] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [3.0.7] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [3.0.6] - 2026-12-07

### Changed

- Update `playwright` from 1.65.2 to 1.65.3, the version `lib/media-render` pins.

## [3.0.5] - 2026-12-06

### Changed

- Shared `gitleaks-rules.json` now syncs from repo-root canonical `vendor/gitleaks/gitleaks-rules.json`; this plugin's copy is byte-identical and nothing else in it changed.

## [3.0.4] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-output.sh`, `hook-json.sh`, and `hook-telemetry.sh` shared modules in `hooks/install-python-deps.sh` (#20855). No runtime behavior change.

## [3.0.3] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [3.0.2] - 2026-12-03

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

## [3.0.1] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [3.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [2.6.9] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [2.6.8] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [2.6.7] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [2.6.6] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [2.6.5] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.6.4] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.6.3] - 2026-11-28

### Changed

- Trimmed `/explainer-video:produce` frontmatter description (903 -> 349 chars, -554 / -61.4%) while preserving narrated/silent ManimCE video production, fresh-context QC, `storyboard.json` 4K stills/chapters/contact-sheet mode, and `/animation:produce` exclusion.

## [2.6.2] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [2.6.1] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.6.0] - 2026-11-27

### Added

- `install_python_deps_enabled` option (boolean, default `false`) in `plugin.json` and `schemas/explainer-video.schema.json` controls the SessionStart `install-python-deps` hook across the plugin default, user layer (`CLAUDE_PLUGIN_OPTION_INSTALL_PYTHON_DEPS_ENABLED`), and repository layer (`docs/conventions/explainer-video.yaml`) through `lib/hook-enabled.sh`.

### Changed

- The SessionStart `install-python-deps` hook now defaults to off per the hook-enablement convention because it installs packages over the network without an explicit request; running `/explainer-video:produce` without the packages prints the one-line install command.

## [2.5.19] - 2026-11-27

### Changed

- The shared redactor copy (`redact.py`) gains a published-output redactor for fleet identifiers; this plugin's own redaction is unchanged.
- The shared redactor copy (`redact.py`) can leave report field names its caller lists unredacted; this plugin lists none, so its redaction is unchanged.

### Fixed

- Redacting a secret at the end of a line no longer joins the next line onto the redacted one.
- A secret whose gitleaks rule marks only part of it, such as a base64 JWT, a Teams webhook URL or a Kubernetes Secret's later data values, is redacted whole; only line breaks and a trailing quote, space or semicolon are kept.

## [2.5.18] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.5.17] - 2026-11-26

### Changed

- Shared `media_captions.py` synced where this plugin carries it, with trailing and inline comments outside the necessary posture removed; no behavior change.

## [2.5.16] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.5.15] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [2.5.14] - 2026-11-25

### Fixed

- `scripts/redact.py` now redacts the whole value of a bare `sk-ant-oat02-` OAuth token, the same
  way it redacts `sk-ant-oat01-`. Claude Code 2.1.332 lets `CLAUDE_CODE_OAUTH_TOKEN` start with
  either prefix
  ([#18984](https://github.com/melodic-software/claude-code-plugins/issues/18984)).

## [2.5.13] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.5.12] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.5.11] - 2026-11-19

### Changed

- The shared `hook-utils.sh`: `hook::git_untrusted_env` prints one stderr line when `GIT_CONFIG_COUNT` is not a number. This plugin's hooks do not call it.

## [2.5.10] - 2026-11-18

### Changed

- The shared `hook-utils.sh` adds `hook::git_untrusted_env`, which passes the overrides `hook::git_untrusted` uses to a child process through `GIT_CONFIG_COUNT`, appended after any pairs the caller set. Both read one override list. This plugin's hooks do not call it.

## [2.5.9] - 2026-11-18

### Changed

- Update `playwright` from 1.65.1 to 1.65.2, the version `lib/media-render` pins.

## [2.5.8] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [2.5.7] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [2.5.6] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.5.5] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [2.5.4] - 2026-11-16

### Changed

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [2.5.3] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [2.5.2] - 2026-11-15

### Changed

- The produce skill runs the stills script by its plugin-root path, like every other script it calls.

## [2.5.1] - 2026-11-15

### Fixed

- A long storyboard title, such as a pull request title near 100 characters, fits the title
  frame: titles over 60 characters set smaller, and over 100 smaller again, instead of failing the
  frame fit check.
- A moment that needs more than one frame spreads its entries evenly over its frames, so a list or
  code hunk one entry over a frame no longer leaves a lone entry on a continuation frame.

## [2.5.0] - 2026-11-14

### Added

- The stills renderer reports each narrated moment held in silence more than 3 seconds past its
  paragraph, because its frames need longer to read: a `SILENT:` line and a `silent_holds` entry
  in `manifest.json`. It is a report, not a defect; the exit code is unchanged.

## [2.4.2] - 2026-11-14

### Fixed

- A code line that wraps at a space no longer fails the frame fit check: the space at the wrap
  point used to hang past the content area's right edge.
- A flow diagram keeps its nodes and arrows on one row, wrapping text inside each node with
  balanced lines, instead of wrapping a node onto a second row after a dangling arrow.

## [2.4.1] - 2026-11-14

### Fixed

- continue long lists onto new frames and fail frames that overflow

  A stills moment whose list does not fit one frame (also-changed files,
  code-hunk lines, risk-map rows) now continues onto as many frames as it
  needs, each labeled "continued, part N of M", all held during that
  moment's narration paragraph and sharing its time by entry count. The
  storyboard contract is unchanged.

  After capture, each frame is fit-checked in the capture browser: any box
  or line of text outside the content area (cut off, in the caption band,
  or over the header) is a defect listed in manifest.json, and the render
  exits 1. The check runs on the final frames, so it catches an overflow
  even when pagination is wrong.

  The bundled frame stylesheet is scaled so the smallest text is at least
  14 px tall in an 888 px wide player, also-changed paths wrap instead of
  running off the frame, before-after lines balance their wraps, and a
  screenshot fits the area above the caption band.

- hold every stills frame long enough to read

  Each frame now has a reading minimum: its visible words at the caption
  reading rate (captions.seconds_per_word), never under the captions-only
  hold's floor (captions_only_hold.min_seconds, 3 s). When a moment's
  frames need more time than its narration paragraph, the moment holds on
  past the paragraph with silence padded into the audio, so later words,
  captions and chapters shift with it and nothing is sped up or cut. A
  frame held under its minimum is a defect in manifest.json and the render
  exits 1.

## [2.4.0] - 2026-11-14

### Added

- The stills renderer's `diagram` moment takes an optional `layout`: `flow` (the default) joins its nodes with arrows as before, while `stack` (layers, top first) and `group` (side by side, under an optional `center` heading) draw no arrows, so a hub, a set of layers or a comparison is no longer shown as a sequence.

## [2.3.0] - 2026-11-14

### Added

- `stills.py --scan-pattern <regex>` (repeatable) adds a pattern the storyboard scan refuses, on top of its floor; a pattern that does not compile fails the scan (exit 4). The produce skill passes the caller's patterns to the renderer and the narration.

## [2.2.0] - 2026-11-14

### Changed

- The stills renderer's delivery now goes to the same fresh-context frame judge as a manim render, given the contact sheets and the narration script, when the `verification` level is `standard` or `strict`.

## [2.1.4] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

## [2.1.3] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

### Security

- `stills.py` binds every file `manifest.json` lists to its final bytes: the video, each chapter
  part and each contact sheet carry a `sha256`, and each screenshot entry is now
  `{path, sha256, sidecar, sidecar_sha256}`, with the image and the sidecar text the scan read
  copied into the output folder, so an uploader can refuse any file whose bytes changed after the
  scan.

## [2.1.2] - 2026-11-14

### Changed

- Shared `media_encode.py` synced where this plugin carries it; no other change to this plugin.

## [2.1.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through `lib/default-branch-file.sh`; levels and messages are unchanged.
- `lib/default-branch-file.sh` reads the last fetched copy of the default branch when the fetch fails, and says it may be stale, instead of exiting 2; the stills settings still never come from the working tree.

### Fixed

- `/explainer-video:produce`'s Related section names only what each related skill does today; it no longer describes
  `/education:illustrate` or the reviewer-media skill as callers of the stills renderer.

## [2.1.0] - 2026-11-14

### Added

- A stills renderer: `/explainer-video:produce` turns a `storyboard.json` into one narrated video of held
  3840x2160 frames with burned captions, chapters, a contact sheet and a `manifest.json`, checked against a luma
  SSIM floor of 0.999 per frame and scanned for secrets and machine data before anything renders. New settings:
  `stitcher` and `frame_stylesheet` (read from the default branch only), `upload_limit_mb`. Playwright for Python joins the requirements;
  its Chromium downloads on the first stills render.
- A shared media library (`media_*.py`, `media_templates/`) vendored from `lib/media-render`: frame capture through
  Playwright for Python, frame templates, storyboard timeline, captions, encode profiles, loudness, verification,
  upload-size splitting, contact sheets and a secret and machine-data scan.

### Changed

- `render.py` muxes, normalizes loudness and builds captions through the shared library; output is unchanged.

## [2.0.1] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [2.0.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [1.1.13] - 2026-11-13

### Security

- The locked Python set pins `soupsieve` 4.0, up from 2.10, which fixes a polynomial-time denial of service in the descendant combinator (GHSA-mmhr-3c5m-f64f).

## [1.1.12] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.11] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.1.10] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.1.9] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.8] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.7] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.1.6] - 2026-11-11

### Changed

- `produce`'s caption-timing pointer links the BBC guidelines' section 4.1 anchor.

No behavior change.

## [1.1.5] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.1.4] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.1.3] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.1.2] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.1.1] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.1.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/explainer-video.yaml`, read from the default branch by `lib/read-verification.sh` and validated by `schemas/explainer-video.schema.json`. Under `light` and `off`, `/explainer-video:produce` dispatches no frame judge, records `verification: skipped (<level>)` and reports the frames as not independently judged; `render.py`'s checks still run.

### Changed

- `/explainer-video:produce` no longer calls a video done on its own read of the frames: step 7 dispatches a fresh-context subagent that judges the delivery frames against the narration script (the beat plan when silent), and a defect it returns sends the scene back to step 4. Your own frame reads stay as the fix loop.

## [1.0.4] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.3] - 2026-11-04

### Changed

- The produce skill's eval suite moved from `skills/produce/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: six legacy cases became eight `pr-*` cases that grade the run's decisions without needing a render to succeed, and the missing-tool case is covered by `ck-notice-runs-own-report` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). `evals.json` is deleted.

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

- The `check` skill is gone. To check this plugin's prerequisites, run `python3 "<plugin root>/scripts/pydeps.py" check --data-dir "<plugin data>"`.

## [0.4.9] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.4.8] - 2026-11-02

### Changed

- The `SessionStart` hook `install-python-deps.sh` starts no process while its ready stamp holds: after a successful install with an interpreter found on PATH, `pydeps.py` writes `<data>/python/.hook-ready`, and the hook skips the interpreter probe, `cygpath` and the ManimCE load probe until the plugin root, a candidate interpreter's resolution, that interpreter's file, `requirements.txt`, `pydeps.py` or `pydeps.json` changes, or the installed set is gone. `pydeps.py run` drops the stamp when the set is missing or a script exits non-zero, and `check` when a row fails, so the next session start probes and rebuilds ([#12258](https://github.com/melodic-software/claude-code-plugins/issues/12258)).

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

## [0.4.7] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.4.6] - 2026-11-01

### Added

- Frozen trigger-probe sets for the two model-invoked skills (`produce` with 19 probes, `check` with 18), for measuring description auto-invocation in a later round.

## [0.4.5] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.4.4] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.4.3] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.4.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.4.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.4.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.3.5] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.3.4] - 2026-10-25

### Fixed

- `prerequisites.json` caps the `python` entry with `below: "3.14"`, so a host whose only Python is 3.14 is reported outdated instead of ready. The install hook runs only on Python 3.12 or 3.13.

## [0.3.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.3.2] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

### Fixed

- Upgrade Pillow to 13.0.0 for GHSA-8g5g-8vmr-9782.

## [0.3.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.3.0] - 2026-10-18

### Changed

- **`/explainer-video:produce` normalizes narrated loudness.** `render.py` runs ffmpeg `loudnorm` in two passes on the narration before the mux, measures the muxed file again, and fails it when its integrated loudness is off the target or its true peak is over the ceiling (`loudness` in the new `scripts/defaults.json`). `report.json` records the source and delivered measurements and whether linear or dynamic normalization ran.
- **Captions are timed to be read.** Each sentence splits into the fewest balanced cues, so no cue is a one-word tail; a cue too short to stand joins its neighbor; each cue stays up for the minimum and the reading time per word where the next cue allows. A cue still under the minimum fails the render; one read faster than the per-word time is a `FLAG:` line (`captions` in `scripts/defaults.json`).
- **Still spans are reported.** Every render lists each span with no change in picture (ffmpeg `freezedetect`) and, when narrated, the words spoken during it, as `STILL:` lines and `stills` in `report.json`. They never fail a render.
- The skill states the read-back frame cap and the summary line says how many animation ends the frame list covers.

## [0.2.14] - 2026-10-16

### Fixed

- The empty-output-folder render test now asserts the folder is still empty after `clear_previous`, so it fails if the cleanup creates files.

## [0.2.13] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.2.12] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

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

- **Files in the project no longer run inside `pydeps.py`.** The version probe runs isolated (`-I`), the load probe and pip run without the working directory on the module path (`-P`), and on Windows the interpreter search skips the working directory, so a `python3.bat`, `sysconfig.py`, `numpy.py` or `pip` package in the project is never run.

## [0.2.11] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.2.10] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.2.9] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.2.8] - 2026-10-04

### Changed

- **Python package notices go to the user only (#6225).** The SessionStart notices for a missing Python or a failed package install are shorter and no longer reach the model: `/explainer-video:produce` prints the repair line itself when it runs.

## [0.2.7] - 2026-10-04

### Changed

- The SessionStart node-notice rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

### Fixed

- The `pydeps.py` helper is now passed to native Python as a Windows path (#6250).

## [0.2.6] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.2.5] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing node goes to the user only, in one shorter line.

## [0.2.4] - 2026-10-04

### Fixed

- **On Windows, `pydeps.py` finds a Python 3.12 or 3.13 that is registered with the `py` launcher but not on PATH** ([#6186](https://github.com/melodic-software/claude-code-plugins/issues/6186)).
  The python.org installer puts no `python3.13.exe` on PATH, so when another Python such as uv's 3.14 owned `python3`
  and `python`, the install the `SessionStart` message suggests still left no interpreter to hand over to. After the PATH
  names, `pydeps.py` now probes each `python.exe` that `py -0p` lists, with the same `PYTHONHOME` and `PYTHONPATH` scrub
  as the handover. The listing launches nothing, so the Python install manager never installs a runtime as a side effect.
  Under Git Bash or Cygwin, when no `python` is on PATH, the hook asks `py` only for `py -0p` and starts `pydeps.py` with a
  listed `python.exe`, a 3.12 or 3.13 one first; when `py` lists none, it gives the missing-Python notice and launches
  nothing, since a `py` launch with no runtime installed installs one. `/explainer-video:check` falls back to a listed
  `python.exe` the same way. `prerequisites.json` declares the launcher as an optional `py-launcher` entry
  with no version probe, so the prerequisite check only looks for it and never launches it.
- **A free-threaded Python 3.13 (`python3.13t.exe`) is no longer taken for a supported one.** ModernGL publishes no
  `cp313t` wheel, so its install failed even when a regular 3.13 came later in the list. The probe now skips a build with
  `Py_GIL_DISABLED` set, on PATH and in the `py -0p` listing, and `pydeps.py` refuses to install under one.

## [0.2.3] - 2026-10-04

### Fixed

- **`pydeps.py` no longer passes its own `PYTHONHOME` and `PYTHONPATH` to the Python it hands over to** ([#6162](https://github.com/melodic-software/claude-code-plugins/issues/6162)).
  Started from a uv-managed Windows trampoline, it forwarded that trampoline's `PYTHONHOME`, so the 3.12 or 3.13
  it handed over to loaded the other version's standard library and died on its first import. The candidate probe and
  the handover now drop `PYTHONHOME`, `PYTHONPATH` and every `UV_INTERNAL__*` marker. When the handed-over Python still
  crashes, the `SessionStart` notice carries the traceback's last line and the repair line instead of the traceback.

## [0.2.2] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.2.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.2.0] - 2026-10-03

### Added

- **Narrated videos, audio first** ([#5862](https://github.com/melodic-software/claude-code-plugins/issues/5862)).
  `produce` writes a narration script (one paragraph per beat) and narrates it with `/speech:narrate`;
  `scripts/narration.py` turns the script's paragraphs and `words.json` into beat start times, and a
  scene's `beat(self, k)` calls hold until each one. `render.py --narration <folder>` muxes the silent
  render with the narration (AAC) and a caption track built from `words.json` (`mov_text`, also
  written as `captions.srt`), and fails the run when a beat misses its narration start by more than
  one frame, when the file does not hold one video, one audio and one subtitle stream, or when the
  video and audio streams differ by more than a frame per animation plus one.
- Without the `speech` plugin, `produce` renders silent and says narration is unavailable; `beat`
  then holds only its `hold` seconds, so one scene serves both.

## [0.1.3] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.1.2] - 2026-10-03

### Changed

- **SessionStart reports a missing node.** One shell-form row runs the shared node-notice, and shared `hook-utils.sh`, `prerequisites.sh`, `prerequisites.ps1` are synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)).

## [0.1.1] - 2026-10-03

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.1.0] - 2026-10-02

### Added

- The `produce` skill: plans the beats of a short explainer, writes one ManimCE scene script, renders
  it at low quality with `scripts/render.py`, and re-renders until every check passes and the frames
  read clean ([#5861](https://github.com/melodic-software/claude-code-plugins/issues/5861)).
  `render.py` fails the run on a wrong stream layout or duration (ffprobe), a blank frame while
  something is on screen, overlapping text, or an element cut off by the frame edge, and extracts a
  frame after every animation for the skill to read back.
- The `check` skill: read-only PASS/FAIL rows for Python 3.12 or 3.13, ManimCE, ffmpeg and ffprobe.
- A `SessionStart` hook that installs the hash-locked `requirements.txt` (ManimCE 0.21.0 with Typst)
  into the plugin data directory through `scripts/pydeps.py`, and `prerequisites.json` declaring
  node, Python, ffmpeg and ffprobe.
