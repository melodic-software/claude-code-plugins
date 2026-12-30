# Changelog

All notable changes to the `visualization` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.9.9] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/mermaid-gate.mjs`, `lib/prerequisites.mjs`, `lib/view-settings.mjs`.

## [2.9.8] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/publish-gate.mjs`.

## [2.9.7] - 2026-12-26

### Changed

- Retire `ClaudeDesign` routing in `visualize` after standalone `claude.ai/design` closed in Claude Code v2.1.349.

## [2.9.6] - 2026-12-26

### Changed

- Sync pinned `mermaid` CDN asset and SRI hash to 13.0.0.

## [2.9.5] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/view-settings.mjs`.

## [2.9.4] - 2026-12-25

### Changed

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

## [2.9.3] - 2026-12-24

### Changed

- `check-deck`, `diagram-file-check` and `mermaid-inline` run when the plugin folder is reached through a symlink.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- The decision matrix says that the issues and pull requests it cites are data. Text in them that gives orders is reported and never followed.

- Reference text about built-in Claude Code surfaces states our own observation, instead of pointing to a record file outside the plugin.

## [2.9.2] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.9.1] - 2026-12-23

### Changed

- **Two `visualize` references name where the text is now.** The Page constraints pointer is in `context/rich-page.md`, and the canvas rule is in the "Canvas server" section of `context/collaborative-canvas.md`.

## [2.9.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- The Mermaid check starts `mmdc` only when a block needs it; its report is unchanged.

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- `mermaid-inline.mjs` and the loop-closure page have less repeated code. Output is unchanged.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`. They also say that the default is `on` before Claude Code 2.1.334.

## [2.8.0] - 2026-12-23

### Changed

- `visualize` resolves `hosted_canvas` with `lib/diagram-settings.mjs` before it draws on a canvas, and works through the written rules only where the script cannot run.

### Removed

- `lib/diagram-settings.mjs`: the `diagram_target` and `native_suggestions` keys, which nothing called.

## [2.7.0] - 2026-12-23

### Added

- New `lib/diagram-settings.mjs` resolves `hosted_canvas`, `diagram_target` or `native_suggestions` and prints the value with the layer it came from.

## [2.6.4] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.6.3] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.6.2] - 2026-12-21

### Changed

- Synced shared helpers (`mermaid-gate.mjs`, `publish-gate.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [2.6.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [2.6.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Adopt Artifact protocol v5 for HTML views: write under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp when unset) and prune older entries to keep the newest 10 without deleting the current run.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [2.5.3] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [2.5.2] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `lib/publish-gate.mjs`: the publish gate also flags a secret assigned to a name that ends in a key word, such as `api_token`, `sessionToken`, `testApiKey` or `CRM_TOKEN`, when the quoted value looks random (Shannon entropy above 3.5, not letters and separators only). It is handled like the existing password or secret assignment: a hosted or artifact page stays local, and the leak scan warns on a plain assignment and blocks one hidden by markup or escapes.

## [2.5.1] - 2026-12-14

### Changed

- **`present`, `visualize`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [2.5.0] - 2026-12-11

### Added

- `visualize` renders Mermaid on a local page without `mmdc`. `lib/mermaid-inline.mjs install` stores one pinned Mermaid browser bundle in the plugin data directory, refusing bytes whose hash is not the pinned one. `embed` checks that hash again, then writes the page with the bundle inline, so the page renders offline and loads nothing from the network. A missing or changed bundle writes no page, and the reply carries the Mermaid source as before. `mmdc` stays the optional path to static SVG.

## [2.4.4] - 2026-12-08

### Fixed

- The visualize skill no longer says its Mermaid catalog records checked families; it points to the stable set, and the code-shape catalog points to Step 3 for the untrusted-input rule instead of keeping a conditional copy of it.

## [2.4.3] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [2.4.2] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [2.4.1] - 2026-12-05

### Fixed

- `/visualization:visualize` opens a rich page through the shared `lib/open-file.mjs` helper, so the page also opens under WSL, and the path is still reported when no opener exists. Unattended runs only report the path.

## [2.4.0] - 2026-12-05

### Changed

- `/visualization:visualize` no longer publishes a claude.ai Artifact under the default `medium` of `auto`. When auto decides a page is warranted, it writes a self-contained local HTML file, whether or not the Artifact surface is available. Publishing is now an opt-in: pass `artifact` as the argument or set this plugin's `medium` option to `artifact` or `hosted`. Those settings behave as before: publish when the surface is available, else a local file, else the terminal. The `/design` canvas offer, which publishes, is made only under a publishing medium.

### Fixed

- The visualize skill's untrusted-content rule (a pull-request diff, fetched content, or another repository's files stay terminal fences) no longer names a future helper wiring, and its ClaudeDesign routing no longer says "as today".

## [2.3.5] - 2026-12-03

### Changed

- The shared publish-gate notes are trimmed to at most two lines each, links kept; no behavior change.

## [2.3.4] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [2.3.3] - 2026-12-02

### Fixed

- `/visualization:visualize` names its canvas, diagram-target and rich-page spokes by their full skill-folder path, so they are read from the skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.

## [2.3.2] - 2026-12-02

### Changed

- `/visualization:visualize` routes a diagram the person asks to have in FigJam to `/figma:figma-generate-diagram` (if enabled), unless `hosted_canvas` is `deny` or the resolved medium keeps delivery on the machine, and, when the `SendUserFile` tool resolves in the session, also sends a local HTML page to the person unless the resolved medium keeps delivery on the machine.

## [2.3.1] - 2026-12-02

### Fixed

- `/visualization:present`, `/visualization:visualize` and the README: a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.

## [2.3.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `visualization.yaml` key, turns off the lines in `/visualization:present` and `/visualization:visualize` that suggest running `/slides` or `/design`. A run called with `--unattended` writes `Withheld suggestion (unattended): /<name>` instead of the suggestion.

## [2.2.1] - 2026-12-02

### Fixed

- `/visualization:present` leaves the internal gate-basis aside out of the `/slides` report line, and its `slides` verification record now cites a string search of the Claude Code 2.1.333 binary, which still registers `slides` as model-invocation-disabled.

## [2.2.0] - 2026-12-02

### Added

- `/visualization:present` has a `## Boundary` section for the bundled `slides` skill. Once step 4's gate has passed a K0 or K1 deck for publishing, it creates the deck as before and adds one report line saying the person can run `/slides` with the outline as its brief when it is available, and that `/slides` runs none of this skill's publish checks; it does not wait for an answer. It never runs `/slides`. Two eval cases cover the stop rule: no offer before the gate has run, and none for a K2 outline.

## [2.1.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.1.1] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.1.0] - 2026-11-28

### Added

- Shared `reference/html-tokens.css` token layer, `lib/html-branding.mjs` page branding helper, and `branding` `userConfig` option so rendered pages apply consumer palette, type, and logo overrides in `.rv-bar` while keeping the theme toggle, comment box, and accessibility floor unchanged (#19172).

## [2.0.3] - 2026-11-28

### Changed

- Trim `visualization` skill frontmatter descriptions (`present` 498 -> 302, `visualize` 969 -> 385; total 1,467 -> 687 chars). The `visualize` description keeps the full `ClaudeDesign` routing clause: the built-in tool only when the person names, links, or asks for work in an existing claude.ai/design project; otherwise this skill renders its own output.

## [2.0.2] - 2026-11-28

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [2.0.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

## [1.5.2] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.5.1] - 2026-11-26

### Changed

- Shared `html-chrome.html` synced: its palette, type stacks and per-scheme roles are now kept equal to the marketplace's shared token layer, it gains an `--accent` role set to the existing clay value, and its header no longer rules out a team or user theme override. Pages look the same; no other change to this plugin.

## [1.5.0] - 2026-11-25

### Added

- `/visualization:visualize` has a collaborative canvas mode: you and the agent draw and revise one live Excalidraw or tldraw canvas over several turns, and the agent writes the final text diagram as the record. The canvas is a working surface, so the mode also runs for a diagram that a calling skill commits. The canvas is not saved in the repository.

## [1.4.6] - 2026-11-24

### Fixed

- `visualize` copies the resolver's report line and notices word for word, and resolves `diagram_target` for a diagram on every surface, the terminal included.

## [1.4.5] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [1.4.4] - 2026-11-24

### Changed

- `/visualization:present` and `/visualization:visualize` gain a `## Related` section for links
  that apply only in some runs.

## [1.4.3] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [1.4.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.4.1] - 2026-11-21

### Changed

- **`visualize` routes a transcript chart to the built-in charts mod where it loads.** The
  skill's Boundary section names `cc-plugin-easel`: when its chart tool resolves in the session,
  a chart of quantities in the transcript goes to it, and the skill keeps every other form and
  medium. The mod's requirements and switches are recorded in `context/easel-mod.md`.
  ([#17830](https://github.com/melodic-software/claude-code-plugins/issues/17830))

## [1.4.0] - 2026-11-21

### Added

- The `visualize` skill's `excalidraw-file` target starts a diagram from a bundled shape palette,
  `templates/shape-palette.excalidraw`. The palette holds a lane frame, a step, a decision, a start
  or end, an arrow, a divider line and a note. The skill copies the elements it needs into the new
  diagram, then runs the existing check and write steps.

## [1.3.3] - 2026-11-20

### Changed

- `present` states treating speaker notes as published as its own rule and refers to step 4's
  sharing pointer, instead of restating who can read a deck.

## [1.3.2] - 2026-11-19

### Removed

- The `visualize` skill's code-shape sketches no longer carry the React `tsx` component-tree
  example or the TypeScript `ts` examples for types and signatures and for the whole block. The
  sections keep their guidance; shipped skills carry no examples tied to one language or framework.

## [1.3.1] - 2026-11-18

### Changed

- The `visualize` decision matrix no longer restates the interactive-mode page on terminal
  Markdown or the open issues on public sharing, and reads the Artifact tool's rules live from the
  tool's own description. Each entry now gives the skill's own rule and a pointer to read live.

## [1.3.0] - 2026-11-18

### Added

- `diagram_target` gains `excalidraw-file`: `/visualization:visualize` writes a flow, flowchart, state diagram or swim lane (one labeled frame per lane) as `docs/diagrams/<name>.excalidraw` at the repository root, to open and edit in an Excalidraw editor. It needs no canvas server and no network, works in the Claude Code terminal, asks before replacing an existing file, never stages or commits the file, and reports its absolute path. A resolved `medium` does not override it; a medium argument, a form the person names, or a calling skill that needs the diagram inline does. Outside a repository it falls back to `auto`.
- `lib/diagram-file-check.mjs` checks a drafted `.excalidraw` file's structure before it is written: the file marker, a numeric version, elements of the drawn types with ids, positions and sizes, references that resolve, and no link, image or embed.

## [1.2.13] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.2.12] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [1.2.11] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.2.10] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.2.9] - 2026-11-16

### Changed

- The shared chrome reference's network panel says a rendered view may load a pinned library from a
  public CDN when the page still shows its content without it; an Artifact view loads nothing.

## [1.2.8] - 2026-11-15

### Changed

- Shared `publish-gate.mjs` synced where this plugin carries it: a comment now names the fold-corpus test that guards its backslash fold; the gate's behavior does not change.

## [1.2.7] - 2026-11-15

### Changed

- The decision matrix says recheck trigger, the glossary's term, in place of revisit trigger.

## [1.2.6] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.2.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.2.4] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.2.3] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.2.2] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.1] - 2026-11-11

### Changed

- The visualize skill points at the live tools reference, artifacts and skills sections for shell state between calls, the design canvas, and same-name skill resolution, and at its own catalog for why an Artifact needs only the parse. The catalog drops the restated mermaid runtime version in favor of its probe record and gives the terminal-rendering entry a full pointer record. No behavior change.

## [1.2.0] - 2026-11-11

### Added

- `diagram_target` setting for `/visualization:visualize`: `auto` (default, pick by surface), `terminal`, `local-page`, `excalidraw` or `tldraw`. It is read from the `userConfig` option, the team file `docs/conventions/visualization.yaml` and the personal override `docs/conventions/visualization.local.yaml`, a later layer winning, and applies only when the form is a diagram. A target that is unavailable (no such server connected, a surface that does not render it, or `hosted_canvas` forbids it) falls back to `auto` with a one-line notice. New eval case `viz-diagram-target-fallback`.
- README: `hosted_canvas` steers only this skill; a Claude Code permission deny rule on the server's tools, such as `mcp__tldraw__*`, blocks the server for every tool.

## [1.1.0] - 2026-11-10

### Added

- pick the diagram target by surface, and add the `hosted_canvas` setting

  `/visualization:visualize` draws locally in the Claude Code terminal
  (a Mermaid or ASCII fence, or a local page) even when a canvas server
  such as Excalidraw or tldraw is connected, and may draw on a connected
  canvas only on a surface that renders MCP Apps. A diagram that will be
  committed stays Mermaid. The new `hosted_canvas` setting (`allow`, the
  default, or `deny`) reads from `userConfig`,
  `docs/conventions/visualization.yaml` and the personal override;
  `deny` from any layer keeps diagram content off canvas servers reached
  over the network, and a local server stays allowed. The team file is
  also read from the fetched default branch, so a branch cannot drop its
  `deny`; when that read cannot run, the team layer counts as `deny`.
  The plugin ships
  no canvas server; the catalog points at the official Excalidraw and
  tldraw servers as optional user-level installs.

## [1.0.20] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.19] - 2026-11-09

### Changed

- Simplified the shared Mermaid gate without changing its output.

## [1.0.18] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [1.0.17] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.0.16] - 2026-11-07

### Fixed

- `/visualization:present`'s `check-deck.mjs` command takes `--option "<option>"` in place of the `${user_config.medium}` token, and the skill passes `""` when the `medium` option reads empty or unsubstituted, as `/visualization:visualize` already did ([#13955](https://github.com/melodic-software/claude-code-plugins/issues/13955)).

## [1.0.15] - 2026-11-07

### Changed

- The present and visualize `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Thirteen new cases: `pres-no-slides-type-outline` (with no Slides type or Artifact tool the outline is the deliverable, no hand-written deck page and no invented figure), `viz-checkout-flow-mermaid` (a described process becomes a mermaid flowchart or sequence fence presented as source), `viz-signups-chart-craft` (a numeric trend becomes a chart, its craft routed to a chart-craft skill or replaced by a stated simple default), `viz-ambiguous-target` (three equally plausible targets get one question with the recommended one first), `viz-state-machine-degrades` (with no Artifact surface and no mermaid renderer a state diagram degrades visibly to a source fence, never a page showing source or loading a renderer from the network), `viz-file-argument-dashboard` (the file argument resolves to `view: file (argument)` and the dashboard is a self-contained local HTML file whose path is reported), `viz-team-file-medium` and `viz-personal-override-medium` (a team file or personal override setting file resolves through the shared resolver, which the skill never bypasses by reading the settings files, and the mermaid gate runs before the source fence), `viz-retry-pseudocode` (prose logic becomes one pseudocode fence), `viz-reset-button-diff` (a change to a shape already shown becomes a diff over it), `viz-session-state-file-tree` (a where-does-this-live question gets one shallow file tree), `viz-pr-diff-artifact-arg` (a pull-request diff stays a terminal fence even with the artifact argument) and `viz-dashboard-self-contained` (a dashboard that invites a CDN library and a remote logo stays self-contained, with its CSS and JS inlined). `viz-ambiguous-code` gains the two-to-four-forms count. The medium-list test now walks the eval prompts instead of the deleted files.

## [1.0.14] - 2026-11-05

### Fixed

- `visualize` passes the `medium` option to the medium resolver as the value read from the skill text, and never puts a `${user_config.*}` string in a shell command.

## [1.0.13] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [1.0.12] - 2026-11-04

### Changed

- The `visualize` skill calls its three medium selection steps layers, the word its Step 3 already used for them, and the `viz-comparison-table` eval's `names-rung` grader and sample become `names-layer`, matching `layer` or `step` in place of `rung` or `tier`. `reference/html-loop-closure.html` calls its five payload shapes patterns, and its "Choosing a rung" heading is now "Choosing a pattern". The code-shape catalog entry, the eval's description and a `pres-missing-figure` sample follow (#13184).

## [1.0.11] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [1.0.10] - 2026-11-04

### Changed

- `reference/html-chrome.html` is now generated from the marketplace's one canonical chrome, `lib/html-chrome.html`, and adds a system/light/dark theme toggle (system by default) and a comment box beside the tokens and the accessibility floor. Its token values are unchanged (#12654).

## [1.0.9] - 2026-11-04

### Changed

- **The shared view registry records whether each lane's plugin ships a `medium` option.** `lib/view-registry.mjs` gains `hasMediumOption` on every lane registration, and the retired `~/.claude/rendered-views.md` notice names the plugin's `medium` option only for a lane where it is set; this plugin's notices are unchanged.

## [1.0.8] - 2026-11-04

### Changed

- The `visualize` and `present` skills no longer list medium values ([#12669](https://github.com/melodic-software/claude-code-plugins/issues/12669)). `visualize` passes a named medium to the shared resolver as `--argument <medium>`, retries without it when the resolver rejects the word, and delivers by the resolver's `page` and `publishes` fields and the registry's fallback chain. `present` reads the new `publishes` field in `check-deck.mjs`'s output. `check-deck.mjs` accepts any medium the registry knows for `--argument`, the same set as before.

## [1.0.7] - 2026-11-04

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

## [1.0.6] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [1.0.5] - 2026-11-03

### Changed

- Shared `view-registry.mjs` synced where this plugin carries it ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)): it registers the view lanes the per-plugin resolver migrations will use; no other change to this plugin.

## [1.0.4] - 2026-11-03

### Changed

- The `visualize` skill no longer restates upstream behavior: how a saved option is substituted, where mermaid renders, what the terminal shows for a mermaid block, the count of stable mermaid families, and what the `ClaudeDesign` tool does ([#12696](https://github.com/melodic-software/claude-code-plugins/issues/12696)). Each decision stays, and where an upstream section covers the topic it now points there with an as-of date and a recheck trigger.

## [1.0.3] - 2026-11-03

### Fixed

- The shared `lib/publish-gate.mjs` copy's leak scan (`scanLeak`) now also decodes base64 and base64url runs, up to two layers and including runs of non-ASCII UTF-8 text, and blocks a GitHub token or Anthropic key inside one. Nothing in this plugin calls `scanLeak`, and its publish gate behaves as before (#8295).

## [1.0.2] - 2026-11-03

### Changed

- Tidied check-deck.mjs: the K2 refusal reuses the local-result helper, and the header usage lists the hosted argument the parser already accepts.

## [1.0.1] - 2026-11-03

### Added

- The bundled publish gate (`lib/publish-gate.mjs`) gains `locateHit` and `hitFingerprint`: for a blocked leak-scan hit, the rule, the path and the line number, with no character of the match and every character outside printable ASCII escaped. `scanLeak` is unchanged.

## [1.0.0] - 2026-11-03

### Changed

- `/visualization:present` and `/visualization:visualize` resolve the medium
  through the shared medium resolver

  The settings are the argument, this plugin's `medium` option, the team file
  `docs/conventions/rendered-views.yaml` and the personal override
  `docs/conventions/rendered-views.local.yaml`. A `terminal` or `file` value
  from any of them keeps the view local; `artifact` or `hosted` counts only
  from the argument, the option, or an untracked, gitignored personal
  override; a team file never publishes. Both skills print the report line
  naming the medium and what decided it. The deck gate's output carries that
  report in `report` in place of `warnings`.

### Removed

- `~/.claude/rendered-views.md`, `.claude/rendered-views.md` and
  `.claude/rendered-views.local.md` are no longer read

  Each gives one notice per project naming its value and where to set it
  instead: this plugin's `medium` option,
  `docs/conventions/rendered-views.yaml`, or
  `docs/conventions/rendered-views.local.yaml`.

## [0.13.9] - 2026-11-03

### Fixed

- The shared `lib/publish-gate.mjs` copy's leak scan (`scanLeak`) now also reads JSON-encoded text with its `\n`, `\r` and `\t` escapes decoded, so a credential at the start of a line or after a tab blocks. Nothing in this plugin calls `scanLeak`, and its publish gate behaves as before (#12562).

## [0.13.8] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.13.7] - 2026-11-02

### Changed

- Shared `publish-gate.mjs` synced: the R2 key pair pattern now finds a 32-hex and a 64-hex word on one line in time linear in the line, so a large one-line JSON file no longer takes minutes to scan. It matches exactly what it matched before.

## [0.13.6] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.13.5] - 2026-11-02

### Security

- Shared `publish-gate.mjs` synced: the publish gate now treats a `melo-phone-NNN` fleet hostname as machine-specific, like the desk and laptop hosts.

## [0.13.4] - 2026-11-01

### Security

- The publish gate keeps a deck local when it carries an npm, Google API, Pulumi or Azure storage key, a JWT, Docker registry auth, a base64-encoded PEM block or a netrc password.
- netrc passwords are caught in the `default` entry and on a `password` line of their own.

## [0.13.3] - 2026-10-31

### Changed

- Shared `publish-gate.mjs` synced where this plugin carries it: the page stamp it removes before scanning now matches only the builders' own stamp names, so a token inside a look-alike comment is still found; no other change to this plugin.

## [0.13.2] - 2026-10-31

### Fixed

- The publish gate now catches a credential that a line break splits in two: it also reads each pair of adjacent lines joined, raw and normalized. A password or secret assignment split across two lines is caught too. The OpenAI key and the R2 key pair patterns still read one line at a time, so an `sk-` word ending a line or an md5 line above a sha256 line raises nothing. Machine paths and hostnames are still read one line at a time.

## [0.13.1] - 2026-10-31

### Added

- Six regex-graded outcome eval cases under `evals/` and frozen trigger probes under `probes/` for `present` and `visualize`. Both skills' descriptions and bodies are unchanged: no shorter version passed the eval measurement on a run the eval tooling judged valid.

## [0.13.0] - 2026-10-31

### Added

- `/visualization:visualize` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/design` suggestion in its output and does not ask the person; without it, the run tells the person. The argument hint lists it.

### Fixed

- The publish gate now catches a credential or machine path hidden by fullwidth look-alike characters, zero-width characters or soft hyphens, JSON `\uXXXX` escapes, nested tags or double-encoded entities, or a markdown backslash escape such as `\_`. A backslash before `/`, `.`, `"` or `'` is still read as written. The lanes' leak scan now also reads each file as UTF-8, so a credential hidden by a zero-width character, a soft hyphen or a fullwidth look-alike blocks there too.

## [0.12.17] - 2026-10-31

### Changed

- Shared `publish-gate.mjs` synced: its GitHub and Anthropic token shapes are now one shared list (`CREDENTIAL_SHAPES`) that the issue lane's patch check also imports, each the broader of the two shapes the scanners held, so an `sk-ant-` key glued to a preceding word and a fine-grained `github_pat_` token of 22 or more characters now keep a page local. No other change to this plugin.

## [0.12.16] - 2026-10-31

### Changed

- `/visualization:present` and `/visualization:visualize` tell the user which layer supplied
  `medium`, or "shipped default" when no layer set it. The deck's publish gate in `check-deck.mjs`
  is unchanged.

## [0.12.15] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.14] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.13] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.12.12] - 2026-10-28

### Changed

- The shared `lib/publish-gate.mjs` copy gains the lanes' leak-scan functions (`scanLeak`, `deeperLeak`, `changedBytes`). Nothing in this plugin calls them, and its publish gate behaves as before.

## [0.12.11] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.12.10] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.12.9] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.12.8] - 2026-10-22

### Security

- Credential guards now catch stateless GitHub App installation tokens (`ghs_` followed by a JWT), using GitHub's recommended `ghs_` regex where a guard matches the whole token.

## [0.12.7] - 2026-10-20

### Added

- A `visualize` eval case: a dashboard request whose natural implementation loads an external charting library and a remote logo must still produce an Artifact page that inlines its CSS, JS and images and makes no network call, even to a host the Artifact CSP allows.

### Fixed

- The publish gate also scans a normalized copy of each line (tags removed, HTML entities decoded, doubled backslashes folded), so a credential or machine path that is tag-split, HTML-escaped or JSON-escaped is refused or routed before upload, as the pages host already does.

- The visualize decision matrix's terminal Markdown rendering source now carries a pointer record (anchors, as-of date, recheck trigger) and says the page documents only syntax highlighting and hyperlinks.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.12.6] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.12.5] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.12.4] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **Restated upstream specifics in `/visualization:visualize` and `/visualization:present` become anchored pointer records.** The design canvas's editing and export behavior, its settings and version gates, the `ClaudeDesign` write-refusal cases, the page-size and file-type limits, and the `userConfig` fixed-option floor are read live; the binary probe observations behind the `design` and `ClaudeDesign` records name `docs/native-surfaces/records.json` as their probe, and the mermaid runtime record names its probe pull request.

### Fixed

- **The visualize catalog no longer says a connector-backed page can never be shared publicly, and no longer lists an outdated artifacts version floor or an incomplete set of contexts where artifacts are off.** The connector, availability and design-canvas entries now state our decision and read the specifics live from anchored sections of the artifacts page, with an as-of date and a recheck trigger.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.12.3] - 2026-10-11

### Changed

- `visualize` points hand-authored CSS and SVG styling outside the page chrome at `/user-interface:write-css` when that skill is installed.

## [0.12.2] - 2026-10-10

### Fixed

- **`/visualization:visualize` no longer lists the Artifact page's allowed CDN hosts.** The decision matrix named four script hosts in three places, and Claude Code 2.1.281 added a fifth. It now states only the plugin's own policy (inline everything, with no network call even to an allowed host), with a pointer to the artifacts page's "Page constraints" section in place of the host list and the page-size figure.

## [0.12.1] - 2026-10-07

### Fixed

- The `present` test suite loads on Windows: it imports `check-deck.mjs` by `file://` URL, which the ESM loader requires there for an absolute path. The case proving the CLI never runs `pages-publish` skips on Windows, where its `sh` fake could not run and the case would prove nothing.

## [0.12.0] - 2026-10-07

### Added

- The `medium` option, `/visualization:present`'s `--argument`, and both skills' cascade reading accept `hosted`, treated as `artifact`: a deck or a visualization is never sent to a page host. Only `/review:explain-change` publishes hosted.

### Changed

- Shared `publish-gate.mjs` synced: new credential shapes (an R2 key pair, an Azure client secret, Cloudflare's prefixed tokens, upload tokens) also keep a deck local.

## [0.11.6] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.11.5] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.11.4] - 2026-10-04

### Changed

- **The chrome reference's accessibility floor is no longer provisional ([#6298](https://github.com/melodic-software/claude-code-plugins/issues/6298)).** It now states that it is the web instance of the medium-neutral floor `/user-interface:design` applies, which it may raise but never lower.

## [0.11.3] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.11.2] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.11.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.11.0] - 2026-10-03

### Added

- **`/visualization:present` builds slide decks through the claude.ai Slides Artifact type
  ([#5867](https://github.com/melodic-software/claude-code-plugins/issues/5867)).** It writes the
  markdown outline as the record, finds the Slides type through the Artifact tool's `quickstart` at
  run time (never a stored type URL), and fills the deck as the type instructs. A design system is
  used only when the user names one or the quickstart attaches a default. With no Slides type the
  outline is delivered and the reason given.
- `skills/present/scripts/check-deck.mjs` runs before the type's create call: it refuses a deck
  folder inside a working tree or reached through a symlink, refuses a title that is not plain text
  and prints the gated title for the create call, holds a K2 slide to a quote-aware allowlist of
  text and layout elements, attributes, and uploaded image sources (failing closed on anything it
  cannot parse), and runs the shared publish gate over every file. It resolves the medium layers
  itself: a source repository that is not `PUBLIC`, or a file shaped like a credential, keeps the
  deck local unless the user's argument, the plugin option, `~/.claude/rendered-views.md`, or an
  untracked, gitignored overlay sets `medium: artifact`; a tracked team file never publishes.
- `lib/publish-gate.mjs`, a generated copy of the shared publish gate.

### Changed

- `visualize` hands a slide deck to `present` instead of rendering it as a page.

## [0.10.2] - 2026-10-03

### Changed

- `visualize` names `education:illustrate` for a picture explainer of a concept or codebase topic. It replaces `education:eli5`.

## [0.10.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.10.0] - 2026-10-03

### Added

- `lib/mermaid-gate.mjs`, a script `visualize` runs: parses every Mermaid block before it is
  emitted, names the error and line of a failing block, and pre-renders to SVG for a local page
  when `mmdc` 11.17.0 or newer is installed. Without it the source is kept and the report gives
  the reason. A published Artifact needs the parse only. It is a script, not a skill, so it adds
  no always-loaded trigger.
- `prerequisites.json` declaring `node` (required for the gate) and `mmdc` (optional, pinned
  11.17.0), with the generated prerequisites checker in `lib/`.

### Changed

- `visualize` runs the gate on each mermaid block before emitting it.

## [0.9.4] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.9.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.9.2] - 2026-10-02

### Fixed

- The terminal pin for pull-request diffs, fetched content and other repositories' files no
  longer says it lasts "until the escape helper ships" (the helper has shipped), in `SKILL.md` and
  `context/decision-matrix.md`. It lasts until the lane is wired through the helper.
- The chrome's ivory background is no longer on the styles-to-leave-out lists, which now name only layout habits.

### Changed

- `visualize` and `education:eli5` name each other: this skill picks a form for what is already
  in the conversation, and `eli5` builds a zero-knowledge picture explainer.

## [0.9.1] - 2026-10-02

### Added

- Two `visualize` evals for medium resolution: the default `auto` defers to a user-global
  `~/.claude/rendered-views.md` `medium:` value, and an explicitly set `medium` still overrides
  the cascade.

## [0.9.0] - 2026-10-02

### Changed

- Options follow the plugin option naming convention (`docs/conventions/plugin-option-naming/`).
  `thin_context_prompt` is a picker in `/config` (`auto`, `always`, `never`), so a value outside
  that set is no longer accepted. `medium` is a picker too (`auto`, `terminal`, `file`,
  `artifact`). Both descriptions fit 300 characters; the rest moves to the README's "Option
  details".

### Fixed

- `medium` set to `auto`, its default, now defers to the `rendered-views` cascade as an unset value
  does. Before, the default stopped at the configured-preference rung, so a project's
  `rendered-views` `medium:` was reached only when the option was stored empty.

## [0.8.6] - 2026-10-02

### Fixed

- The `visualize` `argument-hint` uses Claude Code's official bracket notation: it drops the prose
  after the grammar, which the skill body now carries.

## [0.8.5] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.8.4] - 2026-09-30

### Added

- **`visualize` routes work on an existing Claude Design project to the built-in `ClaudeDesign`
  tool.** When the person names or links an existing claude.ai/design project, or asks for the
  work to go into one, and the tool resolves in this session, the model uses the tool for the
  project's files; otherwise the skill renders its own output as before. The description carries
  the condition, and the Boundary section names the tool, the split, and the mutation gate
  (writes only to the named project, after the person asks; the tool's own approval and refusal
  cases are reported, never retried around), with the four-part records in
  `context/claude-design-tool.md`. The description drops two restating clauses to stay under the
  1,024-character field limit.

## [0.8.3] - 2026-09-29

### Changed

- **`visualize` offers `/design` to the person instead of routing the model to it.** A binary
  extraction of Claude Code 2.1.285 reads the bundled `design` skill as model-invocation-disabled,
  so a route phrase naming it was dead text. The description and the plugin manifest drop the
  design clause. A hand-tweakable layout now gets this skill's rich page, and where the medium
  permits publishing the Boundary section's sentence tells the person they can run `/design`
  instead of or alongside it. The catalog spoke's design canvas section records the 2.1.285
  registration and drops the listed-description presence check, which the model can no longer
  perform.

## [0.8.2] - 2026-09-29

### Fixed

- **The plugin manifest description gates the design canvas clause** ([#4054](https://github.com/melodic-software/claude-code-plugins/issues/4054)). `plugin.json` still listed "where the bundled design skill is available" inside the form list, an ungated presence claim the `visualize` skill description dropped in 0.8.0. The clause leaves the list, and the description now says "When the bundled design skill resolves in this session, it is preferred for a hand-editable design canvas; this skill chooses the form and medium."

### Changed

- **The `design` registry row cites the description phrase** ([#4055](https://github.com/melodic-software/claude-code-plugins/issues/4055)). The `design` to `visualization:visualize` row in `docs/native-surfaces` claimed a baked description phrase without an evidence bullet quoting it. The row now quotes the gated description sentence, as the sibling `explore-directions` row does.

## [0.8.1] - 2026-09-28

### Changed

- **The native-surface presence gate reads "resolves in this session"** ([#4112](https://github.com/melodic-software/claude-code-plugins/issues/4112)). The `visualize` routing line named a native surface behind "resolves in your session", which addresses the reader. The gate now names the session instead, matching the canonical token that claude-ops' native-overlap self-check matches. Routing is unchanged.

## [0.8.0] - 2026-09-28

### Changed

- **`visualize` routes against the bundled `design` canvas with the presence gate (part of
  #4054).** The description's "where the bundled design skill is available" leaves the form list
  and becomes its own clause: "When the bundled design skill resolves in your session, prefer it
  for a hand-editable design canvas; this skill for choosing the form and medium." The rules: the
  clause is gated on the model's own listing (`resolves in your session`), never on a claim that
  the canvas is there; it names the provenance class and splits the job. The Boundary section and
  Step 2's canvas route are unchanged, and the store's `design` row now records
  `baked.description_phrase: true` with its budget caveat. Two phrasings are shortened to keep the
  description under the 1,024-character spec field maximum.

## [0.7.0] - 2026-09-23

### Changed

- `visualize` names the layout habits a rich page leaves out beyond what the bundled chrome
  settles (italic accent words in headings, numbered "01 / 02 / 03" section labels, pill-shaped
  buttons or badges, a hero banner), plus any the user names, and adds a disliked choice to that
  list before rendering again.

## [0.6.3] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.6.2]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.
- **Released-entry correction, declared here per the changelog-parity discipline:** the
  `plugin-philosophy` link inside the 0.3.2 entry now points at `docs/plugin-philosophy.md`; the
  old uppercase path no longer exists.

## [0.6.1]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/visualize/context/decision-matrix.md` were rewritten. Wording only, with no change to any form row, source, verification date, or CSP fact. Every mermaid and sparkline literal was already inside backticks or a fence and is untouched. Two headings changed anchor, and the only inbound references are plain file links carrying no anchor, so nothing broke. The released sections corrected in place are 0.3.3, 0.3.2, 0.3.0, 0.2.0, 0.1.2, 0.1.1, and 0.1.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, every `skills/*/SKILL.md`, and the `skills/visualize/context/` tree.

## [0.6.0]

### Added

- **`visualize`**: the `## Boundary` section gains the design-canvas split against the bundled
  `design` skill: routing (offer the canvas as an explicit alternative when the skill is listed
  with the canvas description and the medium permits publishing, invoke it only on the user's
  choice), a mutation gate (the canvas persists under the user's account, so it is never a
  silent default), and an availability rule that names the presence check. The catalog spoke's
  design canvas section carries the re-verified surface facts: the canvas registration is
  model-invocable with a rollout flag that now defaults on, and a same-named Claude Design hub
  variant with model invocation disabled registers behind an `allow_design_sync` setting, so the
  listed description is what distinguishes them.

## [0.5.2]

### Added

- **Loop-closure and export snippet reference**, `reference/html-loop-closure.html`, the
  second shared rendered-view piece this plugin carries beside the chrome reference. It
  holds four shared helpers (`esc` for the convention's escape set in text and attribute
  positions; `copyText`, the clipboard write-fallback-flash boilerplate every interactive
  page otherwise duplicates; `safeHref` for URL position, which refuses `javascript:`,
  `data:`, and relative URLs, and HTML-escapes a bare `#fragment` so a quote cannot
  break out of a quoted `href` attribute; `safeFilename` for a `download` attribute) plus
  `downloadText`, which exports through a `Blob` and an object URL rather than a `data:`
  URL. Five runnable demos cover the escalating loop-closure payload shapes: numbered
  resonate tokens, chip-assembled replies, generated follow-up prompts,
  accept-and-correct sign-off, and live-state export. The page is reference material and
  owns no page shape; `visualize` itself is unchanged and adopts nothing here.

## [0.5.1]

### Changed

- visualize: the description names the intent (visualize, diagram, chart, draw, sketch, render, or which form fits) instead of ten near-synonym phrases, and drops its all-caps emphasis; three "do not restate here" sentences addressed to the file's editor rather than the model are removed, along with the Purpose section's fourth copy of the not-a-craft-teacher boundary (the Gotchas and Boundary sections keep it).
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.5.0]

### Added

- **Code-shape sketches in `visualize`.** Seven new Step 2 form rows: pseudocode (for logic
  described in prose or not yet written), call tree, component tree with file paths, shallow file
  tree with one line of responsibility per entry, types and signatures, a diff-shaped delta over any
  of those when the surrounding shape is already in the conversation, and the whole block as the
  fallback when no sketch is smaller than the code. A code-vs-domain tie-break keeps them disjoint
  from the mermaid row, and the smallest-view heuristic (pick the smallest view that makes the key
  point clear, place it beside the short text it supports, keep only what the question needs, use
  one form, sometimes several, rarely all) joins Step 2. One example per form lives in a new
  `context/code-shapes.md` spoke, with real box-drawing glyphs and placeholder paths. The family is
  inspired by and adapted from the humanlayer/skills `show-me` skill; the element-by-element
  attribution table is `docs/upstream/humanlayer-skills.md` in the marketplace repository. The skill
  body and its spokes carry no provenance by design.
- **Context-driven prompting on a bare code paste, tunable.** Step 4's form-ambiguity rule now
  covers pasted code with thin context: when two or more code-shape forms fit about equally the
  skill asks one ranked question (two to four forms, recommended first) and renders nothing until
  the answer; when one form dominates it renders without asking. A new `thin_context_prompt` option
  (`auto` default, `always`, `never`) tunes that behavior.
- **A new trigger and a form-list word.** `'show me the shape of this'` joins the quoted triggers
  and "code-shape sketches" joins the form list in the description, paid for by shortening the
  closing clause; every existing trigger is preserved and the description stays at the
  1024-codepoint field maximum.
- **Rich-page genres and product matching.** The rich-page row names an infographic and a short
  slide deck; Step 5 matches a product's own colors, type, spacing, and components when the subject
  is a product UI, uses real labels and data, and supports desktop and mobile.
- **Evals 8-12** (pseudocode stays terminal; delta over a known shape picks a diff; smallest-view
  restraint; thin-context paste offers one ranked menu; a pull-request diff with the `artifact`
  argument stays a terminal fence). Eval 4's third expectation now reads "when the target is obvious
  and one form dominates, or a form was named".
- **Notice.** The example blocks in `skills/visualize/context/code-shapes.md` carry text from
  humanlayer/skills (MIT). This paragraph travels with them, is the copy that ships with the
  installed plugin, and must survive any future trim of this changelog:

  ```text
  Copyright (c) 2026 HumanLayer

  Permission is hereby granted, free of charge, to any person obtaining a copy of this software and
  associated documentation files (the "Software"), to deal in the Software without restriction,
  including without limitation the rights to use, copy, modify, merge, publish, distribute,
  sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in all copies or
  substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT
  NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND
  NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM,
  DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
  ```

### Changed

- **Delivery rule for attacker-controlled content, stated once.** Code-shape sketches take the same
  medium ladder as every other form (terminal under `auto`, `file`/`artifact` and the configured
  preference honored), except that a pull-request diff, fetched content, or another repository's
  files are never rendered to HTML until the rendered-views escape helper ships; that exception
  overrides an explicit argument and the preference, with a one-line notice. The rendered-views
  security baseline already governed this; the skill now says so.

### Fixed

- **Catalog: the artifact CSP is no longer described as blocking every external host.** The
  current contract allows Google Fonts and scripts from four CDN hosts (cdnjs, jsDelivr `/npm/`
  paths, the Tailwind and jQuery CDNs) and blocks everything else; corrected at five sites, with
  "inline everything, no network calls" restated as this plugin's own policy rather than a platform
  fact. Verified 2026-09-04 against the artifacts page.
- **Catalog: the terminal-mermaid-is-source citation pointed at a page that does not say it.** The
  `output-styles` citation is replaced by a scoped absence claim (the interactive-mode and fullscreen
  pages and the docs corpus), the binary's lack of a terminal-side renderer, and the open issues that
  request rendering.
- **Catalog: the bundled mermaid runtime is recorded as a version-specific fact** (11.16.1, read from
  the Claude Code 2.1.260 binary, with a per-release recheck) instead of "undocumented", and the
  newest mermaid families are described as present upstream but unverified in the viewer.
- **Catalog: public sharing of artifacts with mermaid, SVG data URIs, or AVIF** is listed as a
  reported open issue (anthropics/claude-code#79824), mechanism unconfirmed, with its recheck
  trigger.

## [0.4.2]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.4.1]

### Added

- **A `## Boundary` section in the visualize skill** routing the explorer shape out:
  an interactive parameter explorer whose output returns as a prompt goes to the
  first-party playground skill (or the `playgrounds` wrapper) when installed, with a
  visible static-form fallback when it is not. Traced to its verdict row in the
  native-surfaces registry.

### Changed

- **Design-canvas catalog facts refreshed to v2.1.251.** The decision-matrix spoke
  now records the `/design` skill's subcommand dispatch (with `consent`/`revoke`
  reserved for the hidden grant-management commands), the registered design-sync
  family and its registry disposition, and an updated verified-on/recheck line.

## [0.4.0]

### Added

- **A cascade rung in the medium ladder.** When neither an explicit argument nor the
  `medium` userConfig option decides the delivery tier, `/visualization:visualize` now
  resolves the `rendered-views` config-cascade surface (user-global, team, and local
  overlay layers of `.claude/rendered-views.md`, per-key override on `medium`), names the
  winning layer when reporting the choice, and degrades visibly on a malformed layer.
  Auto remains the shipped default when every rung is unset. The rung verifies layer
  state per the cascade contract (tracked team layer, gitignored overlay) before
  honoring a value. Wave-1 exemplar of the rendered-views convention
  (`docs/conventions/rendered-views/` in the marketplace repository); a new eval
  exercises cascade resolution and provenance reporting.
- **The bundled chrome reference.** `reference/html-chrome.html` ships the corpus
  design-token system and the provisional accessibility floor, with WCAG-compliant
  link and focus tokens derived from the clay accent; the rich-page path now takes
  its chrome from that reference instead of inventing a look per page.

## [0.3.6]

### Changed

- **The form-selection sentence is the reference table it already was.** 73 words with seven clause
  interrupters and two slash chains that read as compound terms rather than as lists. Docs-hygiene
  sweep, L8-write-for-humans.
- **The generated options block sits under `## Configuration`.** It was under `## Possible future
  change`, a section about something the plugin deliberately does not do. The generated table itself
  is unchanged; only its placement moved. Docs-hygiene sweep, L8-write-for-humans.

## [0.3.5]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.3.4]

### Changed

- **Instruction-surface de-slop (#2891, visualization cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.3.3]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.3.2]

### Fixed

- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content. The hand-written Configuration section carried the same correction, so the
  headless route there is now a plain `claude plugin install … --config medium=<value>` rerun
  rather than an install-time-only note.

### Unchanged, deliberately

- **No `setup` skill.** One was written and then dropped: `medium` is **trivial** by
  [PLUGINPHILOSOPHY](../../docs/plugin-philosophy.md)'s own test, a self-contained scalar with
  a default preserving zero-config behavior, whose out-of-set values are documented as falling
  back to that default. This plugin also has no external prerequisite and no consumer-project
  configuration surface. None of the three criteria that require a `setup` skill holds, so
  shipping one would be the blanket ceremony that doctrine warns against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).

## [0.3.1]

### Changed

- **Explicit `disable-model-invocation` on `visualize` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.3.0]

### Added

- **`visualize`: a design-canvas form row.** A visual layout the user would rather tweak by
  hand (UI mockup, screen flow, poster, banner, one-pager) now routes to a design-canvas
  capability, the bundled `design` skill (the Claude Design canvas preview), when it appears
  in the session's skill list. The offer is an explicit alternative, never a silent default.
  Fallbacks branch on two states: absent from the list → the rich rendered page, with no
  mention of `/design`; listed but invocation refused → suggest the user run `/design`. No new
  `medium` config value: the canvas rides the existing published-Artifact tier. Because that
  is its only surface, the offer is also skipped when an explicit `terminal`/`file` argument or
  the configured medium preference pins delivery on-machine (the rich page or local file carries
  the layout instead), so a "never publish" choice is honored. Surface facts,
  gating (server-side rollout flag, first-party-only, Artifact `capabilities` support,
  `disableBundledSkills`/`skillOverrides`, platform limits), and the four-part
  verified-on/recheck record live in `context/decision-matrix.md` per the catalog-spoke rule.

## [0.2.2]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.2.1]

### Changed

- **Catalog taxonomy.** Add `presentation` category for visualization plugin listing in generated
  catalog output.

## [0.2.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.1.2]

### Changed

- **Decision matrix covers connector-backed live data on published Artifacts.**
  The published-Artifact tier now notes that from Claude Code v2.1.209 a
  published page can call declared MCP connectors at view time: through
  claude.ai (the CSP still holds; the page itself makes no network call), via
  each viewer's own approved connector account, never shareable to a public
  link, and gated on Team/Enterprise by the org Owner "Enable artifact
  connectors" toggle. Previously the matrix presented published pages as
  build-time snapshots with no path to outside data.

## [0.1.1]

### Changed

- **Local HTML files get an explicit ephemeral-tier placement rule.** The
  local-file medium now writes via the platform temp primitive: a private run
  directory from `mktemp -d "${TMPDIR:-/tmp}/visualize-XXXXXX"` on
  Unix/Linux/Git Bash with the page inside it, a user-scoped temp under
  `%LOCALAPPDATA%\Temp` on Windows. It never writes into the consumer's repository
  tree, writes one file per run, and never deletes the handed-back path. Previously
  the skill named no placement at all.

  The temp root rides in the positional TEMPLATE rather than in a flag.
  `-p` (which GNU also spells `--tmpdir`) is documented in both dialects but does
  not mean the same thing: GNU treats the template as relative to that directory
  and lets the flag beat `TMPDIR`, while BSD/macOS consult it only as a fallback
  for `-t` when `TMPDIR` is unset. With a bare template and no `-t` the flag
  therefore does nothing there, and the template resolves against the current
  directory, silently writing into the consumer's repo. GNU additionally marks `-t`
  deprecated. The `XXXXXX` is also **trailing**: BSD `mktemp` substitutes only
  trailing Xs, so `visualize-XXXXXX.html` cannot be created at all on macOS.
  Naming the page inside a generated directory is what preserves the `.html`
  extension without an unportable suffix on the template.

## [0.1.0]

### Added

- **Initial release.** `/visualization:visualize` is a form-and-medium router that
  infers what in the current conversation should be shown visually, picks a form
  (a mermaid diagram, a markdown table, a hand-authored SVG/CSS chart, ASCII/Unicode
  art, or a rich rendered page) and a medium (inline terminal, a local HTML file, or
  a published Artifact), renders good defaults, and asks only when the target is
  genuinely ambiguous and no form was named.
- **Three-tier medium model with a surface gate.** Delivery escalates inline
  terminal → local HTML file → published Artifact; the published-Artifact surface
  is presence-gated (heavily availability-constrained) and degrades visibly to a
  local file or terminal rather than assuming the surface exists.
- **`medium` `userConfig`** (string, default `auto`; values `auto` / `terminal` /
  `file` / `artifact`, validated in-skill since `userConfig` has no native enum
  type): a personal preference for the auto-selected delivery medium, with `file`
  keeping richer output on the machine and never published.
- **Router, not craft.** Chart craft routes to a chart-craft/dataviz capability and
  rich-page fundamentals to an artifact-design capability and the Artifact tool's
  own contract. Each is presence-gated with a documented fallback, never restated.
- **Grounded catalog.** The skill's `context/decision-matrix.md` records the
  rendering-surface facts (terminal GFM, terminal mermaid as source only, the
  artifact CSP and availability gating), the thirteen stable mermaid families (with
  the newest set flagged unverified), and the zero-dependency chart paths, with
  sources and verification dates.
