# Changelog

All notable changes to the `retro-audio` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.2.41] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [0.2.40] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [0.2.39] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/mu-pasted-nes-score-kept/prompt.md`, `evals/sx-longer-explosion-noise/prompt.md`.

## [0.2.38] - 2026-12-24

### Changed

- `sfx.py` and `mml.py` exit 2 with a message when `--rate` is below 1.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

## [0.2.37] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.2.36] - 2026-12-23

### Changed

- MML scores with repeated notes render faster; the samples are unchanged.

## [0.2.35] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.2.34] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.2.33] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.2.32] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

## [0.2.31] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.2.30] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [0.2.29] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [0.2.28] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.2.27] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.2.26] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.2.25] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.2.24] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.2.23] - 2026-11-23

### Changed

- `music` and `sfx` gain a `## Related` section per the accepted skill-link table.

## [0.2.22] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.2.21] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.2.20] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [0.2.19] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.2.18] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.2.17] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.2.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.2.15] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.2.14] - 2026-11-04

### Changed

- The music and sfx eval suites moved from `skills/<skill>/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: the six legacy cases became six cases, `mu-*` for music and `sx-*` for sfx, that grade the rendered WAV, the success line each script prints, and which skill a near-miss prompt loads ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Both `evals.json` files are deleted.

## [0.2.13] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.2.12] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.2.11] - 2026-11-01

### Added

- Frozen trigger-probe sets for the two model-invoked skills (`music` and `sfx`, 20 probes each), for measuring description auto-invocation in a later round.

## [0.2.10] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.2.9] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.2.8] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.2.7] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.2.6] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.2.5] - 2026-10-13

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

## [0.2.4] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.2.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.2.2] - 2026-10-03

### Changed

- `scripts/audio.test.sh` declares the files it reads without naming them in a `# test-scope:` header, so CI's test selection runs it when one of them changes. Nothing the plugin runs changed.

## [0.2.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.2.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5842](https://github.com/melodic-software/claude-code-plugins/issues/5842)).

## [0.1.2] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.1.1] - 2026-09-29

### Fixed

- `music` rejects an unmatched `]`, a zero tempo (`t0`), a zero default or per-note length, and a
  zero repeat count (`[c]0`) with an `mml.py:` error and exit 1; before, a stray `]` dropped the rest
  of the score silently, `t0` and `l0` raised `ZeroDivisionError`, and `[c]0` repeated twice.
- `sfx` rejects a `--params` value that is not a JSON object, and a null or wrongly typed field, with
  an `sfx.py:` error and exit 1 instead of a traceback.

### Changed

- The docs and the plugin description state what chip presets enforce: the channel count, the noise
  part count, and the `@0` bass waveform, not the hardware voice mix. The `pico-8` preset shares the
  Game Boy and NES pulse duties, which the PICO-8 manual does not document, so the description no
  longer calls them PICO-8 duties.

## [0.1.0] - 2026-09-28

### Added

- `sfx` renders one effect from an sfxr-style parameter object, or from the coin, jump, laser, and
  explosion presets, to a 16-bit mono WAV (#4404).
- `music` renders an MML subset (tempo, octave, length, volume, duty, repeats, a noise note) through
  Game Boy, NES, and PICO-8 channel limits.
- The pixel-art campfire scene ships a loop rendered from `examples/campfire.mml`. The scene file
  holds the WAV; neither plugin imports the other.
