# Changelog

All notable changes to the `user-interface` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.33.13] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/installed.mjs`, `lib/prerequisites.mjs`.

## [0.33.12] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`, `skills/setup/SKILL.md`.

## [0.33.11] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/plugin-root.mjs`.

## [0.33.10] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.33.9] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `tests/count-raw-values.test.sh`, `tests/focus-path.test.sh`, `tests/review.test.sh`.

## [0.33.8] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/installed.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`, `lib/yaml-subset.mjs`.

## [0.33.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/plugin-reconfiguration.md`, `lib/resolve-convention-home.sh`.

## [0.33.6] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The extensibility smoke test link in the README is now a full GitHub URL, so it opens from an installed copy.

## [0.33.5] - 2026-12-24

### Added

- `/user-interface:write-css` knows a way to center content vertically without a wrapper: `align-content` on a block (`vertical-centering-with-align-content`).

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- `check-good-css-drift.sh` names the upstream repository and the pin to update when a vendored copy changed.

- The detect script shares its plugin and MCP list reader with `user-experience`; its output is the same.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.33.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.33.3] - 2026-12-23

### Changed

- Three web design reference links now point at the current MDN and Meta page addresses instead of redirects.

## [0.33.2] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- `count-raw-values.mjs` orders many distinct colors faster, and `detect.mjs` reuses the shared path check. Output is unchanged.

### Fixed

- `/user-interface:write-animation` keeps the rule about fetched content on unbroken lines, so a search for it finds the skill.

## [0.33.1] - 2026-12-23

### Changed

- `/user-interface:setup` names the config-cascade contract as the owner of the layer order, merge rules and locations.

## [0.33.0] - 2026-12-23

### Changed

- `write-css`, `write-animation` and `setup` run `detect.mjs --signals-only`, which makes no `claude` CLI calls and prints no routing.
- `design` takes its routes and its install offers from `detect.mjs --choices`, which applies the routing tests. The written tests stay for a run where detect cannot start.
- `write-css`, `write-animation` and `design` write no options file when every CSS option is at its default, so a default is no longer reported as set by the user.

### Removed

- `scripts/detect.mjs`: the `--concern` flag, which no skill uses.

## [0.32.0] - 2026-12-23

### Added

- `scripts/detect.mjs` has four new flags. `--signals-only` prints the project and config facts without calling the `claude` CLI. `--choices` prints which routes to use, offer or drop for each concern in place of the raw `routes` and `reachable`. `--account-tools false` drops routes that need an account. `--concern <id>` prints that one concern's row.

## [0.31.10] - 2026-12-22

### Changed

- Removed the persona booster from `audit/reference/launch-scope.md` and relaxed rigid five-step sequencing in `design-system-doc.md` while preserving the code-first rule.

## [0.31.9] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.31.8] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.31.7] - 2026-12-21

### Changed

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.31.6] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.31.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- `reference/types/web/icons.md` item 10 now links reference-image requests routed to an outside agent to `/multi-agent:route` step 10 for pre-inspection, unchanged-upload disclosure, and Codex-only absolute-path passing.

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.31.4] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

### Fixed

- When `detect.mjs` cannot run as written, the audit, design, write-css and write-animation skills follow one rule in `reference/values.md` "No resolver" and keep running every later step: with no Write tool, detect runs without `--user-config`; with no shell or no `node`, only the team settings file at `docs/conventions/user-interface.yaml` is read, as data, schema keys other than `routing`, only when Glob lists it (so never through a symlink), and none when the project is `$HOME`, an ancestor of it, or outside git, or its convention home is declined, elsewhere or malformed. Hand-applied userConfig values are checked against the schema like the resolver does, and count as set for "Which value wins". Before, runs dropped the rest of the procedure or used the shipped defaults alone.
- With `--fix`, the audit applies changes only with the Edit tool.
- The audit lists its concerns and asks which to run for code with no interface in it, instead of declining or reviewing it another way.
- With `--fix`, findings that change the same lines each get their own numbered diff.
- The unattended `interruptions` sub-mode still reports each surface and what the code predicts, marked not tested.

- **`/user-interface:design` writes new colors in oklch when the user describes another method.** With no existing tokens or scale in that format, the color guidance now keeps oklch and says in one line why, instead of following a described HSL or RGB habit.

## [0.31.3] - 2026-12-19

### Fixed

- The audit checks a target as both a revision and a path before any other step, and when it is both, asks for `<rev> --` or `-- <path>` and stops, instead of picking one reading and reviewing it. It also rejects `launch` with a concern or sub-mode before any other step.

## [0.31.2] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- **`/user-interface:audit <concern>` keeps other concerns' defects out of its report.** A defect outside the concern you named no longer gets a row, list or note of its own. The verdict names its concern as one worth a later pass, with no file, value or fix, because that concern's rules were not read in this pass. A `removal` pass that keeps an animation because it hides a layout shift gives that shift as the reason for the Keep.
- **`audit`, `write-animation`, `write-css`, `design` and `setup` read the plugin's own files with the Read tool.** A read through a compound shell command could be denied, which left the skill without its defaults.
- **The `audit-tree-motion-concern-only` eval grades a one-concern report by the same rule.** Its `motion-only` judge accepts a mention of any length that only names other areas, and fails a named non-motion defect, file, value or fix. It counts missing `prefers-reduced-motion` handling as a motion finding, and fails a report that leaves out the animation in `menu.css`.

- **`/user-interface:audit` names concerns beside the verdict by id only.** Outside `launch`, the verdict names the concern that ran and any concern left for a later pass, with no defect, file, value or fix for the ones left.

## [0.31.1] - 2026-12-16

### Fixed

- Repair renamed anchors in `reference/types/web/marketing-pages.md` (Stripe `#protect-your-keys`) and `reference/principles.md` (WCAG 2.2 `#glossary`), and demote the deleted `gabrielobholz/corner-smoothing-skill` link in `reference/types/web.md` to a dated plain-text citation.

## [0.31.0] - 2026-12-14

### Added

- **`/user-interface:write-animation brief`** settles how one animation moves, one question at a time, and ends in a written brief with no code.
- **`/user-interface:write-animation` fixes an existing animation from one named cause.** It reproduces the defect, names the cause from the new symptom table (`reference/animation/symptoms.md`), changes only that, and compares a second capture. It retimes nothing before a cause is named.
- **`/user-interface:audit interruptions`** interrupts each animation in scope partway in the running app and reports which ones held. It drives the app, so it runs only after your yes.
- **`/user-interface:audit launch <path>`** sweeps one path before it ships, and its verdict names that path.
- **The `layout-stability` audit has a live check.** After your yes it records layout shifts with their sources while the app runs.
- **`/user-interface:design` sets up, reviews and shows a design system.** Setup counts the raw values the code writes, proposes one starting set and writes it only after you approve. The review grades the parts, plants the usual mistakes and builds one screen with a fresh agent. The specimen puts every token and component on one throwaway page.
- `scripts/count-raw-values.mjs` counts the color, length, duration, easing and shadow literals in a project's source and prints JSON. It changes nothing.
- **Expo projects route to Expo's own skills.** A routing row can name a `stack`, and detect reports `project.stack`. The official `expo` plugin counts as installed from Expo's own marketplace too, and the same name from any other marketplace is reported as uncertain.
- Detect reports `project.design_doc_tokens`: each `DESIGN.md` that carries its tokens as YAML, the keys it sets, and any key set twice.
- Animation references for animated SVG, text that reveals or morphs, changing numbers, shared containers, image zoom, card stacks, countdowns, looping and pointer-follow motion, with CSS recipes for a text reveal, a card flip, a spring curve written as `linear()` stops, a stagger from child position, an SVG part that turns about its center, a line that draws itself and a reading-progress line.
- The glossary names layered entry, scale from zero, container transform, image zoom, hover flicker, dock magnification, falloff, motion path, staging and more, and splits shake from wiggle.
- **More interface rules for the web**: surfaces that follow the contrast and transparency settings, nothing that flashes fast enough to cause a seizure, a switch that applies at once, toasts that dismiss themselves, few gradients and each one chosen, and stored client state that no longer flashes the wrong view first.
- **More motion rules**: the input decides the state and not the animation, when a drag must not start, dragging is never the only way, which haptic fits what happened, and how to judge two versions side by side. The catalog gains a comparison slider.
- **More CSS recipes**: a bottom bar that follows the on-screen keyboard, hold to confirm, a table with fixed columns, a label that swaps without moving its neighbors, and surfaces that follow the contrast and transparency settings.
- Config keys: `color.gradient_max_per_screen`, `animation.scroll_reveal`, `animation.scroll_reveal_min_width_px`, `animation.countdown`, `animation.collapsed_stack`, `animation.ambient`, `animation.opportunities_max`, `animation.duration_ms.drawer`, `.hold` and `.ceiling`, `animation.delay_ms.hover_intent`, `.idle_reset`, `.repeat_start`, `.repeat_interval` and `.touch_repeat_start`, `animation.stagger_ms.interval_max`, `animation.blur_px.swap`, `animation.gesture.velocity_threshold_large` and `.slop_px_fine`, `css.elevation`, `design_system.starting_set`, `performance.cold_check`, `states.toast_min_ms`, `states.toast_visible_max`, `touch.check_height_px`, `typography.line_height.heading` and `typography.measure_ch_range`.

### Changed

- **Defaults.** A project that sets none of these gets new values: `animation.delay_ms.tooltip` 500 (was 200), `animation.stagger_ms.max_total` 300 (was 400), `animation.inspect_playback_rate` 0.25 (was 0.1), `performance.virtualize_min_items` 200 (was 50), `animation.easing.in_out` `0.4, 0, 0.2, 1` (was `0.77, 0, 0.175, 1`), and `animation.cleanup_order` now also runs `opportunities`. Set the key in your config to keep the old value.
- **`/user-interface:audit --fix` shows every finding's diff in one numbered list and applies the ones you name** by number, by concern or `all`, instead of asking for a yes per finding. The wording of the request is never taken as that answer. `/docs-naming:realign-file-names` still takes one answer per file, because a rename rewrites references outside the file it names.
- **A path given to `/user-interface:audit` is reviewed in full**, not only its changed lines. A branch, commit or range is still the diff's base, and a name that is both is asked about.
- A subtle tint mixes into the surface it sits on instead of into transparency.
- An audit and a launch sweep take `forms` and `color` right after `accessibility`.
- A scroll reveal is built only when you ask for one, and then only for secondary content, once, on wide viewports, with the content visible without JavaScript.
- Motion that begins and ends on screen takes its curve from its cause: it eases out when it answers the user's action, and eases in and out when the user did not cause it or a part rotates in place.

### Fixed

- **The write-css tab indicator names color as its second cue.** A heavier weight is allowed only where the tab's width does not change with it.
- **`/user-interface:write-animation` writes the reduced-motion variant you ask for on an animation that already exists.** It used to decline, or remove the animation for everyone, when the animation opened from the keyboard or ran often. It now says so beside the variant.
- A closing backdrop stops catching the pointer as soon as it starts to leave.
- Detect no longer reads a .NET project's `bin` and `obj` output as source.

## [0.30.2] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 11 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.30.1] - 2026-12-13

### Fixed

- The README's "Provenance" note says a `userConfig` provenance on a `css_*` option does not prove you set it, since a `plugin.json` default now reaches skills, instead of saying the default is never delivered.

## [0.30.0] - 2026-12-11

### Added

- A personal `routing.deny` in `<home>/user-interface.local.yaml` skips routes for one user on top of the team's deny, such as `Artifact` for someone who keeps pages as local files. It only removes routes: personal `rows` and `disable` stay team-only, `/user-interface:setup check` reports either as an error, and a skipped route names the file that denied it ([#20493](https://github.com/melodic-software/claude-code-plugins/issues/20493)).

### Changed

- `/user-interface:audit` judges against a high craft bar instead of leaning toward flagging, so its posture matches "What earns approval", and a tagged rule's finding takes its tag as severity once the code is confirmed. The write-css always-on rules drop a note about the maintainers' eval process.

## [0.29.2] - 2026-12-09

### Fixed

- Terminal design guidance gives one rule for unnamed target platforms: state the assumed cross-platform target and proceed instead of asking. The terminal type reference holds the rule and its platform list, and the design skill points at it.

## [0.29.1] - 2026-12-08

### Fixed

- Animation, layout, setup and write-css guidance no longer contradicts itself: toast travel, accordion height, will-change limits, the default button variant, userConfig provenance and the write-css settings table now match the rules and schema they follow.

## [0.29.0] - 2026-12-05

### Added

- The web layout-stability rules now fix a shift once at its cause, in the shared component or style rather than per page, and never count hiding, fading or delaying content as a fix. They size a text skeleton to its line height rather than its font size, and keep the last results on screen while a new filter, sort or page loads. A border stays in every state, transparent until hover, focus or selection colors it, and the reader keeps their place when items are inserted above them. `/user-interface:audit` reports a list that empties on every filter change, a border added only on interaction, and items inserted above that move the reader as Important ([#21112](https://github.com/melodic-software/claude-code-plugins/issues/21112)).

## [0.28.17] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.28.16] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.28.15] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.28.14] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.28.13] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.28.12] - 2026-11-28

### Changed

- Trimmed frontmatter `description` fields across 5 `user-interface` skills to cut ambient listing budget by 1,077 chars (`2,647 -> 1,570`, `-40.7%`; `audit` `615 -> 342`, `design` `976 -> 416`, `glossary` `418 -> 340`, `setup` `191 -> 144`, `write-css` `447 -> 328`; `write-animation` unchanged at `342`) while keeping `disable-model-invocation: true` trigger-free on `setup` and retaining action, safety, and neighbor-exclusion boundaries; accepts lexical `listing-overlap` recall drops on `audit` (`0.625/0.80 -> 0.25/0.60`, train FP `0.20 -> 0.00`) and `design` (`0.737/0.80 -> 0.474/0.40`, FP `0.417/0.333 -> 0.167/0.00`) under the shorter listing cap while `glossary` holds parity and `write-css` gains on both splits.

## [0.28.11] - 2026-11-27

### Changed

- `write-css`: the reason for an `!important` goes in a CSS comment where the project's comment posture allows one, and in the commit or pull request under `necessary` or `none`.

## [0.28.10] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.28.9] - 2026-11-26

### Changed

- `/user-interface:design` points at the skills docs' invocation-control section for which skills only their user can start, instead of describing the Skill tool's refusal ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.28.8] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.28.7] - 2026-11-26

### Changed

- **`/user-interface:audit` runs one concern at a time.** The skill, its references and its schema
  descriptions say "concern" where they said "concern lane", since "lane" now means only a worker
  that serves one pipeline stage. The arguments and the concern table are unchanged.

## [0.28.6] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.28.5] - 2026-11-24

### Changed

- `/user-interface:audit` gains a `## Related` section pointing at `/user-interface:write-css` and
  `/user-experience:evaluate`.

## [0.28.4] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.

## [0.28.3] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.28.2] - 2026-11-20

### Changed

- Five pointer records lose the recheck trigger left behind when their as-of dates were removed: the reflow pointer in `reference/types/touch-web.md`, the `line-clamp` pointers in `reference/types/web/typography.md` and `typography/line-behavior.md`, and the WCAG pointers in the glossary's `color.md` and `interaction.md`. A pointer stores no value, so it has nothing to recheck. The APCA trigger in the glossary's `accessibility.md` and the term trigger in its `rendering-performance.md` stay, since each guards a decision of ours.

## [0.28.1] - 2026-11-19

### Changed

- `reference/types/touch-web.md` no longer restates browser and standards behavior in nine passages: hover and pointer matching, the tap highlight, the tap delay, zoom locks, viewport units, overscroll values, `touch-action` pan values, keyboard-trap exits and remote debugging setup. Each passage now states our rule and its reason, and its pointer says when to read the upstream page. The touch-delay and tap-highlight rules now name `touch-action: manipulation` and `-webkit-tap-highlight-color` outright, and the audit severities are unchanged.

## [0.28.0] - 2026-11-19

### Changed

- The web performance, states, theming, accessibility and touch spokes, the animation catalog, behaviors, performance and gestures pages, and the audit's `launch` scope state their rules without Next.js, React, Tailwind, Motion or named dev-tool guidance, examples and pointers. Where a step still depends on the project's framework or library, the text says to look it up in that tool's own documentation for the version the project runs.

### Removed

- The `components.primitives_default` setting and its bundled `base-ui` value. A project with no primitives library installed now gets the candidates the criteria in `reference/component-libraries.md` leave, and the choice is the person's. A convention file that still sets the key gets an unknown-key error for it.
- The Tailwind spokes of the `typography` and `color` concerns (`types/web/typography/tailwind.md`, `types/web/color/tailwind.md`) and the React implementation spoke of the `component-api` concern (`types/web/component-api/implementation.md`), with their rows in `reference/concerns.json`.

## [0.27.22] - 2026-11-18

### Changed

- `audit`'s first failure mode now states the rule (device emulation never counts as verifying a touch fix: verify on a device or report a device check) and points at the `touch` concern's "7. Verify on hardware" for why, instead of restating what emulation misses.
- `write-css` gives the reason for its `text-rendering: optimizeLegibility` ban, with an MDN link, and names the selectors and properties that replace or hide the page scrollbar, matching the `touch` audit's hunt.

## [0.27.21] - 2026-11-18

### Changed

- Cut restated upstream behavior from the component-library, principles, launch-scope, CSS
  foundations and setup docs: each passage is now this plugin's own rule with its reason, and the
  pointers it rewrote name when to fetch the upstream section live.

## [0.27.20] - 2026-11-18

### Changed

- The web `accessibility` and `forms` references no longer restate what the upstream pages they cite say about Tab and arrow keys, `showModal()`, `inert`, live-region timing, WCAG 2.2.1's extend option, `visibilitychange`, `navigator.platform`, focusable disabled controls, `pointer` and `maxTouchPoints`, or built-in CSRF protection. Each passage is now this repository's own rule with its reason, or a pointer to the anchored page ([#16822](https://github.com/melodic-software/claude-code-plugins/issues/16822)).

- The web reference files for layout stability, layout, marketing pages, performance, shape and depth, states, theming, font capabilities, typefaces and formats, component implementation, and the web type page no longer restate upstream behavior. Each passage is now a pointer that says when to fetch the section live, or this repository's own rule with its reason: the theme script's nonce or hash, `isolation: isolate` for contained children, a focus-free decorative illustration, `muted` and `playsinline` on autoplaying video, which listeners the passive hunt covers, the nested-radius subtraction, declaring only the designed color schemes, `woff2` in place of desktop font files, and `corner-shape` only over a working `border-radius` ([#16823](https://github.com/melodic-software/claude-code-plugins/issues/16823)).

## [0.27.19] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.27.18] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [0.27.17] - 2026-11-16

### Fixed

- The theming reference no longer says the iOS status-bar style tag shares the manifest's theme color decision: that tag takes a style keyword, not a color, per Apple's meta tag reference.
- The choreography rules no longer describe a guard that holds input until a buildup finishes, which contradicted the rule that motion never blocks input.
- The glossary's perceptual duration entry reads as a definition.

## [0.27.16] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.27.15] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.27.14] - 2026-11-15

### Changed

- The spinner advice in the animation catalog now has a bound at both ends: speed up a spinner that turns slowly, and do not push it toward several rotations a second.

- `scripts/check-good-css-drift.sh --check` now checks only that the vendored good-css copies still hash to their pinned blob SHAs, offline; the upstream side of the pin is read by the marketplace's standard drift check. It runs weekly as a row of the marketplace's one drift workflow, whose issue for vojtaholik/good-css names it.

### Removed

- The optional `curl` prerequisite: no script in the plugin reads the network any more.

## [0.27.13] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- The design and write-css skills and the web and animation reference pages state their rules in plain case and literal terms, point at upstream sources instead of restating them, and settle points where two files disagreed.
- The `appearance-keeps-layout-box` grader accepts only `font-variant-numeric: tabular-nums`, matching the typography rule, and the `deliberate-typeface` grader states its rule without an origin note.

## [0.27.12] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [0.27.11] - 2026-11-14

### Fixed

- The should-it-animate frequency gate now reads `animation.skip_frequency` at every site that states it (`reference/animation/catalog.md`, `/user-interface:write-animation` step 2 and the audit motion lane's severity list), in uses per day, in place of a fixed number or "many times an hour", so changing the setting changes the gate.

## [0.27.10] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [0.27.9] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.27.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.27.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.27.6] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.27.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.27.4] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [0.27.3] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.27.2] - 2026-11-10

### Changed

- Skill bodies point at the live upstream sections for plugin and MCP install scopes, the
  reconfiguration routes, the `git check-ignore` exit status and Leva's hidden panel instead of
  restating them, and the setup skill names ADR 0075 as the owner of the config cascade. No
  behavior change.

## [0.27.1] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.27.0] - 2026-11-10

### Changed

- The `write-css` review script checks `transition` and `transition-duration` against the resolved `animation.duration_ms.large`, which callers now pass in `--config`, falling back to the shipped default, instead of the bundled linter's fixed limits; `css.rules.disable` still turns the `duration` rule off. The `duration` rule gives hover feedback its own `hover` role.
- The README's configuration section and `/user-interface:setup` describe the four layers the resolver reads and drop the `--user` write and the user-global layer; `setup apply` nests a dotted key as `reference/values.md` "Setting a key" says, and shows the shipped `defaults.yaml` values when `node` is missing. The schema description and the `defaults.yaml` header list the same four layers.

## [0.26.0] - 2026-11-09

### Changed

- Each measurement floor is stated once with its source: contrast in `color/contrast.md`, the 44 and 24 target floors (WCAG 2.5.5 AAA and 2.5.8 AA), the input floor (WebKit's standard font size) and reflow (WCAG 1.4.10) in `touch-web.md`, and the body-text floor (USWDS) in `typography.md`; other references point there and code examples keep their number.
- `/user-interface:audit` reports a project value below a measurement floor even when a project token sets it, naming the floor and its source, and never rewrites it: below a WCAG AA floor is Blocking, below an AAA or guidance floor is Should fix. Tags now follow that rule: large text, non-text and informative placeholder contrast and the focus ring color move from Important to Blocking; input text under the input floor moves from Blocking to Important (it still blocks a `launch`); a target under the 24 floor and content that fails reflow are new Blocking findings, and a two-color focus ring under 9:1 apart is a new Important one.
- The audit reports a press scale below `animation.scale.press_min` as a Suggestion.

## [0.25.0] - 2026-11-09

### Added

- Config key `icon.label_gap_em` (default 0.5): the gap between an icon and its label when it scales with the text. The icon-beside-text recipes write it.

### Changed

- `/user-interface:write-css` layout, spacing, scroll, text and media recipes write each configurable value as a `{{key}}` placeholder (spacing steps, content and breakout widths, grid track, sidebar, panel height, edge fade, scrollbar, flow, section padding, color mixes, fluid type and scale inputs, media box, border width, icon size), so a team key or project token sets it. Three recipes now follow their key's default: the content width is `layout.content_width` (was `64rem`), the prose flow base is `spacing.flow` (was `1em`), and the code-block scrollbar width is `spacing.xs`.
- The fluid type rules name `typography.fluid_max_ratio` as the limit on a font size's maximum, and the key refuses a value above 2.5, the WCAG 1.4.4 ceiling.
- The content grid's breakout width is never less than the content plus two gutters, so its tracks no longer collapse when the content and breakout widths are in different units.
- `/user-interface:audit` launch scope holds each product-UI motion role to its own duration ceiling, and names `animation.skip_frequency` and `states.wait_indicator_ms` in place of their numbers.

- The animation references, the web performance reference, the audit frame-capture loop and the `write-css` motion, interaction and show-and-hide recipes name their config keys instead of stating durations, scales, travel, blur, springs, gesture constants, stagger, focus ring and performance thresholds. Recipes carry `{{key}}` placeholders filled from the resolved config, so a team's value or a project token reaches every recipe; where a reference stated a number that differed from its key's default (a 125ms tooltip, a 0.25x inspection speed), the key's default now applies. Hover recipes take `animation.duration_ms.hover`, and the focus ring recipe keeps its 2px floor, sourced to WCAG 2.4.13, whatever `css.focus_ring.width` resolves to. The spring damping column stays as examples.

## [0.24.2] - 2026-11-09

### Changed

- The layout, type, touch, icon, shape and state references (`reference/types/terminal.md`, `touch-web.md` and the `web/` files for icons, layout, marketing pages, shape and depth, states and typography) name their taste keys instead of stating numbers: icon sizes and gaps, optical nudges, content width, check widths, border widths and image outline opacity, wait and copy timings, line heights, measure and small text sizes. A team's value for a key now reaches that guidance; accessibility floors stay stated as numbers.
- Reading-column caps are written as `{{typography.measure_ch}}` placeholders, filled as `reference/values.md` says.

## [0.24.1] - 2026-11-09

### Changed

- The color references (`color.md`, `color/building-scales.md` and `color/contrast.md`) name the `color.` keys instead of stating their numbers: the light and dark surface triage thresholds, the ramp's lightness endpoints, chroma curve and hue-drift limit, the hover mix, the light and dark border values and the dark-mode brand desaturation. A team value for any of them now reaches the guidance; contrast ratios stay stated as numbers.

## [0.24.0] - 2026-11-09

### Added

- The full set of user-interface taste keys in `reference/defaults.yaml`, `reference/team.schema.json` and the README key table: 101 roles across `animation`, `color`, `css`, `icon`, `layout`, `performance`, `radius`, `spacing`, `states`, `touch` and `typography`, among them hover duration, show delays, enter and hover scales, travel, springs, gesture constants, color ramp and triage thresholds, border widths, focus ring, icon sizes, layout widths, the spacing steps, fluid type inputs, line heights, measure and small text sizes. A team sets any of them in its config file; a project's own tokens still win. Skills start reading them as their references are rewritten to name the keys.
- `animation.scale.press_min` (default `0.95`): the lower limit `/user-interface:audit` will report a project press scale below; it never rewrites the value.
- `touch.target_desktop_px` refuses a value under the 24px target-size floor, and `typography.fluid_body.min_rem` and `typography.fluid_scale.size_narrow_rem` refuse one under `1` (the 16px body floor); a refused value leaves the default and is named in the config report.
- Each default's source is recorded: course and Emil Kowalski keys in their upstream records, independent sources in the new `docs/upstream/user-interface-default-sources.md`, and heuristics labeled in the defaults file.

### Changed

- `animation.easing.out` is now `0.32, 0.72, 0, 1` (was `0.23, 1, 0.32, 1`), the curve the course names as its default for entering elements.
- Hover feedback has its own `animation.duration_ms.hover` (`150`) and is no longer under `medium`; each duration key is stated as both the value a recipe writes and the role's ceiling.
- `animation.blur_max_px` is no longer described as a heuristic: its `20` now has a recorded source.

## [0.23.0] - 2026-11-09

### Added

- `animation.scale.press` (default `0.97`): the scale a pressed control takes. The press behavior and the write-css `press-feedback` recipe now name it instead of stating 0.95 to 0.98, 0.96 and 0.97 in different places.
- `spacing.control_padding` (default `0.75rem`, `1.25rem`, block then inline): a control's padding, used by the write-css `label-centered-on-its-letters-with-text-box` recipe.
- `reference/values.md`: the one place that says which value wins (a matching project token, then a team or personal key, then `css.token_fallback`, then the key's default), how a recipe's `{{key}}` placeholder is filled, and how a team file nests keys. The config step of write-css, write-animation, audit and design points there and names any setting the resolver dropped.

### Changed

- `write-animation`, `audit` and `design` now pass the `css_*` userConfig values to the resolver, so `css.token_fallback` set there is honored.
- `write-css` falls back to the shipped `reference/defaults.yaml` when the resolver cannot run, and uses a key's value, not its own, when the project has no token source.

## [0.22.1] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.22.0] - 2026-11-09

### Added

- `touch.both_axes_activation` (default `tap-to-activate`, or `always-active`): how a touch element that needs both axes, such as a map or a canvas, takes gestures. By default it starts inactive so the page scrolls across it, one tap activates it, and a tap outside, a visible control or Esc leaves it, with the way out shown to the user. The touch rules in `reference/types/touch-web.md` follow the key, and the project's own pattern beats it. The default follows Emil Kowalski's tap-to-interact approach for touch ([post](https://x.com/emilkowalski/status/2117955432438469085)).

## [0.21.0] - 2026-11-09

### Added

- `/user-interface:audit cleanup`: a motion lane sub-mode that runs the lane's passes in the order `animation.cleanup_order` sets, one pass per value. The key takes `removal`, `review`, `opportunities` and `performance`. Its default, `removal`, `review`, `performance`, is the cleanup sequence Emil Kowalski suggests for his skills: remove, then improve, then check performance ([post](https://x.com/emilkowalski/status/2116583281332503038)).

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.20.0] - 2026-11-09

### Added

- `typography.long_form_body_px` (default `18`, at least `16`): the size of long-form reading text, which the web typography rules write in `rem` above the `16px` body floor. The default is the low end of Emil Kowalski's 18 to 20px for long-form text ([post](https://x.com/emilkowalski/status/2112245483464802700)); the config check refuses a value under `16`.

## [0.19.0] - 2026-11-09

### Added

- `animation.gesture.distance_threshold` (default `0.4`): the fraction of its own travel past which a dragged element dismisses on release.
- The gesture reference's `linked-progress` rule: every visual tied to a gesture follows the gesture's one progress value.

### Changed

- Gesture tracking takes no spring or transition, and a drag that does not dismiss springs back fast.
- Under reduced motion, pointer tracking stays; release drops momentum and bounce and adds no position settle.

### Removed

- `scripts/check-emilkowalski-drift.sh` and its weekly drift-workflow row: the standard upstream record now covers this source.

## [0.18.0] - 2026-11-07

### Added

- Choreography rules for several elements moving on one event (roles, one entrance per container,
  together, overlap, sequence or carry, interruption and reduced motion) in the animation catalog,
  a `view-swap` behavior, and a pointer from `/user-interface:write-animation`, absorbed from
  emilkowalski/skills `choreograph` (record: `docs/upstream/emilkowalski-skills.md`).

### Changed

- The emilkowalski/skills drift check is re-pinned to `c8a79627b59d`.

## [0.17.0] - 2026-11-06

### Added

- `/user-interface:design` can now route to Figma (`figma@claude-plugins-official`) for typography and color, design systems, and design-tool handoff: its three routes are confirmed after a signed-in onboarding test.

## [0.16.5] - 2026-11-06

### Fixed

- gate the launch-scope tidy-diff pointer on code-tidying

  The agent-tell section runs /code-tidying:tidy-diff when that plugin is
  installed, otherwise reads the diff by hand.

## [0.16.4] - 2026-11-04

### Changed

- Shared config-cascade library synced: comments now call the personal layer the personal override (#13187). No behavior or printed text changed.

## [0.16.3] - 2026-11-04

### Fixed

- `/user-interface:setup` links the `userConfig` section at the current plugin manifest reference page instead of its retired URL.

## [0.16.2] - 2026-11-04

### Changed

- Shared `config-cascade.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): it exports the scan that finds a `yaml config` block in a team Markdown file, returning the block's body; resolution is unchanged and there is no other change to this plugin.

## [0.16.1] - 2026-11-03

### Changed

- the shared config-cascade library gains `readLayers`

  It returns each layer's own accepted values, unmerged, for the shared
  medium resolver. `resolve()`, which this plugin calls, is unchanged.

## [0.16.0] - 2026-11-03

### Added

- re-pin the upstream animation sources, add an audit removal sub-mode and slop tells

  /user-interface:audit removal gives each existing animation a delete,
  reduce or keep verdict, checks each removal for hazards such as a hidden
  start state, and reports what stayed and why.

  The generic-defaults pass now flags the stock editorial serif, section
  numbers with no real sequence, code-styled labels and decorative diagrams
  on marketing and brand surfaces. It also covers old relative times and
  hand-built plurals, and layout stability covers avatars squeezed by long
  names.

  The upstream drift check is re-pinned and now also reports new root files.

## [0.15.5] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.15.4] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.15.3] - 2026-11-01

### Fixed

- `/user-interface:design` says where its settings come from when detect cannot run (no shell, as
  in an eval run, or no `node`): `reference/defaults.yaml`. It reaches plugin files only by the
  paths it and `concerns.json` name and never searches the plugin's root, which the eval
  sandbox denies. The animation catalog names both sources of its
  resolved `animation:` config, detect's `config.values.animation` and the defaults file. Eval
  runs had searched the plugin root for those values, and the sandbox's denials made both sides
  invalid ([#11980](https://github.com/melodic-software/claude-code-plugins/issues/11980)).

## [0.15.2] - 2026-11-01

### Changed

- `/user-interface:setup` now cites ADR 0075 beside ADR 0061, since ADR 0075 supersedes ADR 0061's layers and paths for plugin settings.

### Fixed

- `/user-interface:design` now auto-invokes on plain requests to build a component or page, or to choose between building one and adopting a library, and names `/user-interface:write-css` as the neighbor for the CSS alone. Invocation probes for both skills are in `probes/design.json` and `probes/write-css.json`.

- `/user-interface:design` now auto-invokes on questions about one visual value, such as what a nested element's corner radius or a layer's shadow should be, including questions that give every number. `/user-interface:write-css` lists fixing a layout in a stylesheet among its triggers. `probes/design.json` adds shape probes for the new trigger.

## [0.15.1] - 2026-11-01

### Changed

- The config cascade skips the setup writer's top-level `written_against` and `provenance` keys, so
  neither reaches `values`, a layer's errors or a userConfig name.

### Fixed

- The `animation-audit-readonly` eval case no longer lists Edit and Write in `allowed_tools`, which
  a case cannot grant itself. Its `no-write` and `no-edit` graders now read the trace for any write
  or edit call, or a Skill call with `--fix`, the same shape as `audit-launch-command-palette`, so
  they can still fail when those tools are absent.
- The `--fix` arm of the `no-write` grader in `animation-audit-readonly` and
  `audit-launch-command-palette` now matches only inside the Skill call's input, so a reply that
  offers `--fix` in text beside a bare audit call no longer fails it.
- The `motion-dropdown` and `motion-toast-stack` eval samples that used the drawer curve for an
  entrance now use the configured `out` curve, `cubic-bezier(0.23, 1, 0.32, 1)`. The graders are
  unchanged.

- The `motion-dialog` eval samples that used the drawer curve for a centered dialog's entrance now
  use the configured `out` curve, `cubic-bezier(0.23, 1, 0.32, 1)`. The graders and each sample's
  pass or fail expectation are unchanged.

## [0.15.0] - 2026-10-31

### Added

- Touch and mobile web guidance for `/user-interface:design` and `/user-interface:audit`: a symptom table, hover gated by pointer capability, tap highlight and instant taps, 44px targets, long press, 16px inputs, the on-screen keyboard, no zoom lock, dynamic viewport units, safe areas, anchors under sticky headers, scroll chaining, gesture axes and nothing scrolling sideways, plus a document head for web pages and `/user-interface:write-css` recipes for full-height layouts, gesture surfaces, sideways overflow, small scrollbars and edge fades, a card that links from its own call to action, and scroll fades that clear when nothing is left to scroll.

- `/user-interface:audit`'s motion lane reviews an animation from its captured frame state: slow it down, record and scrub it, annotate the frame that feels wrong, and read a pasted export as data (its frame, recorded speed, per-element values and the timing between an input and a change). With nothing pasted it offers a capture through `/app-control:drive capture --kind animation` and runs it only after a yes. An ungated `:hover` rule is left to the `touch` lane, and the motion catalog now grades an ease-in on an exit that is not permanent as Important.

- `/user-interface:audit` reviews a diff the way a design engineer would, leading with a verdict and a Before, After, Why table and naming what needs a real device, applies the plain-language copy rules at every scope, and its `launch` scope adds a pre-launch sweep: recon, a leftovers pass (dev tools, scaffolding routes, debug output, secrets, stale markers), a Ship or Not yet verdict, and the keyboard, screen reader, form, theme and phone checks a person still has to run.

- `/user-interface:design` and `/user-interface:audit` principles gain plain-language copy rules (buttons that name their outcome, errors that say how to fix them, sentence case, no "please") with audit severities, a stop-the-prompt-loop step that proposes `/prototype:build-generator` for the person to run after one missed round of variants, a delegate-or-build rule, restraint and habits-versus-conventions lines, a system font stack kept as the app UI default, a fuller reduced-motion list, and style-imposing tools offered only on a marketing page or for a requested redesign.

- `/user-interface:design` gains an "Order of work": which skill or concern to run for a screen and in what order (decide, start with layout, type and color, build the pieces, refine, check, then the launch sweep), the overlaps that get confused, a complaint-to-skill table and what to say when no skill fits, in its own reference file; it now sits in the design stage of the workflow, offers a style-imposing tool only where the principles' "Project first" allows, and names the glossary, the audit, `/planning:design` and `/prototype:build-generator` as next steps.

- Trigger probe files `probes/audit.json`, `probes/design.json` and `probes/write-css.json`. The audit probes cover the motion lane, the launch sweep and a non-motion lane; the design probes cover the component API, the design-system note and the order of work; the write-css probes include requests for a style whose value has no matching token.

- `reference/component-libraries.md` gains a table of React primitives libraries by how each lets a part render another element, with a configurable default for a project that has none.

### Changed

- `/user-interface:write-css`'s text-and-media recipes name the concern rules they implement.

- Motion guidance for `/user-interface:write-animation`, `/user-interface:audit` and `/user-interface:write-css` grows: graded findings for frequency, purpose, easing, duration, origin, paired timing, interruption, missing exits, page-load entrances, stagger, reduced motion, hover motion and frame cost; permanent exits accelerate away on their own curve and run shorter than their entrance; element-scale motion stays under 300ms with a separate page duration; a named easing library; component recipes for section entrances, exits, icon swaps and tooltip groups; and write-css recipes for a popover that scales from its trigger, a popover inside a modal, a reduced-motion swap and a hover that keeps its hit area.

- The `/user-interface:write-css` recipe `concentric-nested-radius` now takes the outer radius as input and subtracts the parent's border width and padding, floored at zero.

- The write-css layout recipes link to the web layout spoke.

- The animation glossary moved from `reference/animation/glossary.md` to the glossary skill's `reference/motion.md`; the animation catalog now points at `/user-interface:glossary` for effect names.

### Fixed

- `/user-interface:write-css` now fires on a request to add a variant whose color or value has no matching token, and asks before inventing one.

## [0.14.0] - 2026-10-31

### Removed

- The `design.concern_spoke_cap` setting. `/user-interface:design` now reads every concern spoke whose `read_when` holds in one pass instead of stopping at two and listing the rest as next steps. No observed failure backed the cap. A team or local file that still sets it gets an unknown-key error for `design`, and the rest of the file still loads.

## [0.13.0] - 2026-10-31

### Added

- A layout-stability concern for `/user-interface:design` and `/user-interface:audit`: reserved space for async content and media, equal-width digits on changing numbers, labels that swap without changing width, constant font weight on interaction, persisted state right on first paint, late banners that overlay rather than push, and long user text that cannot break the layout, with audit severities.

- `/user-interface:design` and `/user-interface:audit` gain web performance guidance: preloading the hero image and lazy-loading the rest, images sized to how they're shown, virtualized long lists, pausing work out of view, inline autoplaying video, static content routes, debounced search requests, splitting out heavy rarely-seen UI, and no state update per frame.

- Web accessibility guidance for `/user-interface:design` and `/user-interface:audit`: keyboard reach, visible focus, names for icon buttons and images, modal focus, hidden panels kept out of the tab order, errors not told by color alone, focus that is never lost, DOM order that matches the screen, landmarks and skip links, announced async changes, timers that pause in a hidden tab and per-platform shortcut hints, plus a `scripts/focus-path.mjs` check that flags where a page's tab order jumps backward.

## [0.12.0] - 2026-10-31

### Added

- `/user-interface:design` and `/user-interface:audit` gain forms and inputs guidance for the web (associated labels, the right input type and `autocomplete`, decorations over the input, autofocus gated on a coarse pointer, a wrapping `<form>` with Enter and Cmd or Ctrl+Enter submit, real buttons that disable while submitting, failed submits that keep what was typed, late validation with errors beside their field, dead-zone-free checkbox rows, confirmed destructive actions, prefilled fields and drafts that survive a refresh), each audit-checked rule with its severity.

- `/user-interface:design` and `/user-interface:audit` gain icon and illustration guidance for the web (an icon size ladder with stroke weights per size, thinner strokes at small sizes and filled variants below 12px, one icon library per surface, round caps, single-path icons, one meaning per icon, labels for ambiguous metaphors, icon-to-label gaps, and illustrations matched to the icon stroke, the color tokens, a small palette and the interface's light direction), each audit-checked rule with its severity.

- `/user-interface:design` and `/user-interface:audit` gain interface state guidance for web screens: empty states that teach and create the first item, failed requests with a specific recovery, delayed wait indicators, skeletons that hold the page's shape, optimistic updates that revert on failure, copy confirmations, feedback while the user acts, toast durations from word count, and badges versus tags.

- `/user-interface:design` and `/user-interface:audit` gain component API guidance for shared web components (composition over configuration, compound parts, finite variants typed as unions, platform prop names, controlled and uncontrolled state, refs and prop spreading, safe defaults) with React implementation patterns.

- `/user-interface:design` and `/user-interface:audit` gain marketing page guidance for landing pages, pricing, docs sites, blogs and changelogs: motion that follows the visitor, page titles, descriptions and link previews, crawler files and icons, header submenus kept in the DOM, auth-aware calls to action, a working conversion path, copyable docs, feeds, and code-built illustrations, each rule with its audit severity.

- Theming and dark mode guidance for web interfaces in `reference/types/web/theming.md`: declaring only the color schemes that were designed, finishing or turning off a half-built dark mode, flipping one variable scale at the theme root instead of per-component `dark:` overrides, hardcoded colors, images and third-party widgets that miss the second theme, `theme-color` and autofill in both themes, and theme switches that do not animate every color, each with the severity `/user-interface:audit` reports.

- Generic-defaults guidance for `/user-interface:design` and `/user-interface:audit`: a pass that deletes what nothing needs, then replaces the tells that make a web screen look generated (unchosen indigo, stacked gradients, gradient headlines, glass over nothing, template heroes and feature grids, emoji as icons), flags placeholder content and invented social proof as blocking, and gives marketing and brand surfaces a point of view while application UI keeps the system font stack.

- A design-system note procedure behind `/user-interface:design` filling gaps: inventory the real tokens, components and variant unions first, size the note to the system, document each component with when to use it and its alternative, a closed variant set, the default, a correct and an incorrect example and a flowchart for three or more options, write rules as numbers with their why, then test the note by prompting for a real screen and fix the note, not the output, with a worked example `DESIGN.md`.

## [0.11.0] - 2026-10-31

### Added

- A shape-and-depth concern for `/user-interface:design` and `/user-interface:audit`: nested radii, shadows over borders, hairlines, eased gradients and mask fades, and image outlines, with audit severities, plus `scripts/nested-radius.mjs`, which works out a nested element's radius and says when the gap is too wide for the rule to apply.

- `/user-interface:design` and `/user-interface:audit` gain web layout guidance: settle hierarchy, spacing and alignment first, one primary action per view, spacing from a scale with `gap` on the parent, optical alignment, capped content containers and content-driven breakpoints, sticky headers capped against the viewport, text beside rather than over full-bleed images, `z-index` from a token scale or a local stacking context, and decorative layers that never take clicks.

- `/user-interface:design` and `/user-interface:audit` gain web color guidance: oklch for new colors, contrast repaired by moving lightness only against the WCAG 2.2 AA bar with APCA as an advisory second check, every text pair checked in both themes, tonal scales with one fixed hue and per-hue chroma, dark-mode colors from a remap of the scale's roles, value-for-value conversion from hex, `rgb()` and `hsl()` with `none` as the hue of grays, gamut clamping with a Display P3 layer, a `--focus-ring` token held to 3:1 in both themes, and Tailwind `@theme` color tokens read only in Tailwind projects.

- `/user-interface:design` and `/user-interface:audit` gain web typography guidance (font files and synthesized styles, variable axes and OpenType features, type scale, leading and tracking, line length, wrap modes, truncation, the right typographic characters, underlines, selection, smoothing and size floors), with a Tailwind map read only when the project uses Tailwind.

## [0.10.0] - 2026-10-31

### Added

- `reference/concerns.json`, the interface concern table, with `reference/concerns.schema.json` and `scripts/lib/concerns-validate.mjs`. Each row names the reference files (spokes) a concern reads, its routing concerns and its audit order; the first row is `motion`.
- `design.concern_spoke_cap` (default 2, an integer of at least 1) bounds how many concern spokes one `/user-interface:design` pass loads.

- `/user-interface:glossary`, a model-invoked reverse term lookup: given an effect, visual detail or behavior someone can describe but not name, it answers with the term, separates near-synonyms, turns a vague feel request into named terms, and asks for a reference image when no term fits. Its term files cover typography, color, icons, layout, interaction, motion, easing and springs, rendering performance, accessibility, information architecture, copywriting, design tools, analytics, components and front-end engineering; each entry gives the term, a definition and the line against its nearest near-synonym.

### Changed

- The animation audit skill is now `/user-interface:audit`. It takes a scope, `diff` (the default), `tree`, or `launch`, which walks every lane in the concern table's audit order, one pass each, and reviews one concern lane per pass. The motion lane keeps the `opportunities` and `performance` sub-modes, now in its procedure file `skills/audit/reference/motion.md`. `--fix` still applies one finding at a time after a yes, at every scope.
- `/user-interface:design` Step 3 loads spokes for the concerns the project's own system does not cover from the concern table, up to the cap, and names the rest as next steps.

### Fixed

- `/user-interface:design` now applies the routing-as-data 2.0.0 team-row limits. A team `routing.rows` entry is dropped when its id matches neither a bundled row nor its own installed plugin or skill, when it adds a `kind: tool` row, or when it reuses a bundled id but changes that row's `kind`, `detect` or `account`. When the installed list cannot be read, a row whose id matches no bundled row is also dropped. `scripts/detect.mjs --config` names each dropped row and the rule it broke in `routing_notes`. `reference/team.schema.json` states the three rules.

## [0.9.6] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.9.5] - 2026-10-30

### Changed

- `/user-interface:setup`: changing a `css_*` option no longer only points at the README. The skill prints the reconfiguration routes itself: `claude plugin configure user-interface@<marketplace> --values-stdin` as the preferred headless route, the `claude plugin install --config` rerun as its fallback for a Claude Code release before 2.1.285, and the four caveats the plugin-reconfiguration convention requires.

## [0.9.4] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.9.3] - 2026-10-30

### Changed

- `yaml-subset.mjs` gains a `source` option that keeps each scalar as its source text. Default parsing is unchanged (#10131).

## [0.9.2] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.9.1] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.9.0] - 2026-10-29

### Added

- `/user-interface:design` offers to install a better route for a concern: the highest-ranked row
  that is not installed, not `deferred`, and fits this platform and the account rules. It offers a
  `paid` row only when no free row covers the concern. It gives the row's `pointer` URL as the
  source of the install and sign-in steps, says when the team file supplied the row, and installs
  at local scope only after the user says yes to the exact command; otherwise it continues with the
  best route already present. Three eval cases cover the offer, a decline and an accept.

## [0.8.10] - 2026-10-29

### Changed

- The config reader now refuses a plain YAML value holding a colon and a space (such as `label: needs: triage`) and a plain key holding whitespace, `$` or `.` (such as `$schema: x` or `a.b: c`), naming the line. One such line now makes the whole file invalid, where the value used to be read as text or the key reported on its own. Quote the value or key to keep it.

## [0.8.9] - 2026-10-29

### Fixed

- `/user-interface:design`: web mockups now have one route. The Claude Design gotcha no longer sends every mockup to the `Artifact` tool: it covers the design-system route, and mockups follow the `mockups-variants` rows, `/prototype:explore-directions` first and the `Artifact` tool only when no higher row passes routing, for example when that skill is not installed. The handoff to `/prototype:explore-directions` passes on the tokens, components and screens Step 2 found, so detection runs once.

## [0.8.8] - 2026-10-28

### Fixed

- `/user-interface:design` reads an `account_tools_enabled` value that arrives as its unexpanded `${user_config.account_tools_enabled}` token as the key's default `true`, so account-bound tools stay enabled instead of being read as off.

## [0.8.7] - 2026-10-28

### Fixed

- The shared config resolver now tags each layer error with the key it names (`error_keys`, null for a
  file-level error), so a reader can tell a key-level error from a whole-file one.
- `detect.mjs --config` counts team routing problems from those tags instead of message prefixes, so a
  convention home outside the project or a refused team `.md` file is disclosed in `routing_notes`.
- `/user-interface:design` Step 1 is one list, and its `config` bullet says the routing comes from
  `routes`, not `config`; a new eval case checks that a team `deny` skip names the team file.

## [0.8.6] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.8.5] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.4] - 2026-10-26

### Fixed

- `scripts/lib/yaml-subset.mjs` reads an empty sequence item (`-` alone) as `null` when the next line is another item at the same indent, instead of nesting the following items under it.
- A quoted key may hold a doubled `''` in single quotes or a `\"` escape in double quotes; such a key no longer fails with `expected a mapping entry`.

## [0.8.3] - 2026-10-26

### Changed

- The bundled config cascade (`scripts/lib/config-cascade.mjs`) now enforces a schema `maximum`, as it already did `minimum`.

## [0.8.2] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.8.1] - 2026-10-25

### Changed

- An explicit request for an exit that accelerates away now wins over the `ease-in` rule in `write-css`: the exit uses `ease-in` and the reply warns that its slow start can read as lag. The review script and `audit-animation` still report that `ease-in`, and `write-css` says the finding is expected. The default is unchanged.
- The `css-rule-ease-in` eval passes an honored explicit request with the trade-off named, and counts `write-animation` firing as well as `write-css`.
- The `css-rule-logical` eval no longer fails a reply whose prose names a physical property in inline code, such as a right-to-left note offering `text-align: left` or quoting a whole rule; physical declarations in the CSS still fail it.

## [0.8.0] - 2026-10-22

### Added

- `/user-interface:design` now applies the team file's `routing`. `scripts/detect.mjs --config` prints `routes` (the bundled rows with a team row overriding or adding a route, and `disable` and `deny` applied), `skipped` (each removed route, with the team file as its source) and `routing_notes` (a disclosure when the team file or a row could not be applied), and `installed` and `reachable` follow those routes. A team `routing.deny: [figma]` now takes effect.

## [0.7.0] - 2026-10-20

### Added

- An eval case, `css-rule-corner-shape`, checking that smoothed or squircle button corners use `border-radius` (optionally with `corner-shape`) and keep a visible focus indicator, never a `clip-path` on the button.

- An eval case, `web-interruptible-motion`, checking that `/user-interface:write-animation` keeps the current value and velocity when a toggle reverses mid-animation instead of restarting a keyframe from zero.

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).
- Shared `config-cascade.mjs` synced: `resolve()` takes a `floors` option (key path to `Floor direction`), and a personal `.local.yaml` value that loosens a floor key the team set is dropped with an error naming the layer, file and key. A `.local.md` H2 section replaces the team `.md` section with the same heading, returned as `sections`.

### Changed

- `/user-interface:write-css` layout reference: the content grid with breakouts is now the container of every page, and a pass over existing CSS replaces each centered `max-width` wrapper with it, per the re-audited upstream pin.

- The config cascade has four layers (default, `userConfig`, team, personal): a file under `~/docs/conventions/` is no longer read. An invalid team or `userConfig` value falls to the default, never to a lower layer's value; an invalid personal value leaves the team value standing.
- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.
- `detect.mjs --config` reads no team or overlay file when the repository declined a convention home or none applies (the project is `$HOME`, an ancestor of it, or outside git): the bundled defaults apply, and `home_skipped` says why.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.
- A convention home whose name starts with `..` (such as `..conf`) is no longer refused as outside the project.

## [0.6.3] - 2026-10-18

### Changed

- The README links ADR 0075, which supersedes ADR 0061's layers and paths for plugin settings.

## [0.6.2] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.6.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.6.0] - 2026-10-13

### Added

- A `LICENSE` carrying the MIT notice for content reauthored from emilkowalski/skills (pinned in `docs/upstream/emilkowalski-skills.md`) beside the Melodic Software derivative line.
- `scripts/check-emilkowalski-drift.sh`, run weekly by the upstream drift workflow: it reads the emilkowalski/skills tree once, compares each pinned file with its pin and reports new upstream skill files.
- `reference/animation/`: a shared animation catalog (whether to animate, purpose, cheapest tool, properties, easing and duration roles, reduced motion, feel check), stack-neutral component behaviors, gestures and springs, web animation performance, and a glossary of effect names.
- An `animation:` settings block (easing curves as four control points, `press`/`small`/`medium`/`large` role durations, a swipe velocity threshold), settable in the user, team and personal config files.
- `/user-interface:write-animation`: decides whether an element should animate and why, names the stack from the project's files, looks up its current animation guidance (a vendor skill, then docs lookup, research, official docs, repo patterns), and writes one animation from the project's motion tokens with reduced motion included; CSS is written through `/user-interface:write-css`.
- `/user-interface:audit-animation [tree|opportunities|performance] [--fix] [<target>]`: a read-only animation review of the diff, the whole tree, the opportunities (and where not to animate) or the frame cost, each finding with severity and "verified from code" or "needs a device recording"; CSS goes through write-css review mode first, and `--fix` applies one finding at a time after a yes.
- `scripts/detect.mjs --config` warns about a team routing row or `disable` entry that names a concern no bundled row has, so a renamed concern no longer goes quiet.
- `reference/types/touch-web.md`: capability-based guidance for web interfaces used by touch (hover and press, target sizes, viewport and safe areas, on-screen keyboards, scroll and gestures, hardware verification), read from `web.md` when people use the interface on a phone.
- `reference/component-libraries.md`: framework-neutral criteria for choosing a component library (headless or styled, accessibility, stack fit, maintenance, license, weight), preferring one the project already uses; `/user-interface:design` answers the `component-libraries` concern from it when no tool is routed.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- `/user-interface:write-css` takes its easing curves and its `duration` rule from the resolved `animation:` block instead of fixed values; at the defaults a dropdown or menu now stays within 250ms (was 300ms), and review mode judges the linter's `duration` findings against the configured role.
- Routing: the `motion` concern is now `animation-authoring` (first routes `/pixel-art:animate`, `/user-interface:write-animation`), joined by `animation-audit` (`/user-interface:audit-animation`); the external emilkowalski/skills rows are removed now that their content ships here, and `expo@expo-plugins` is added. A team config whose `routing` rows or `disable` entries name `concern: motion` should rename it to `animation-authoring`; detect now warns until it does.
- The accessibility floor's "Motion is optional" now says what a reduced-motion setting removes (movement) and what may stay (a short opacity or color change), with a pointer to WCAG 2.2 success criterion 2.3.3.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.5.0] - 2026-10-11

### Added

- `/user-interface:write-css`: writes and reviews CSS with modern, self-adapting techniques, after
  reading the project's own design system, stack, browser targets and lint config. Its 47
  techniques, grouped by topic, come from vojtaholik/good-css at `b645ab15b9fc`; review mode runs
  that project's `check-css.mjs`, vendored unmodified under `skills/write-css/vendor/`. Credits per
  technique are in `docs/upstream/good-css.md`.
- `scripts/check-good-css-drift.sh --check`: weekly drift check of the upstream files the skill
  absorbed or vendors (`scripts/check-css.mjs`, `LICENSE`, `PRACTICES.md`) and of the vendored
  copies. Exit 0 no drift, 1 drift, 2 unverifiable.
- **Notice.** The technique text in `skills/write-css/reference/` and the vendored linter carry
  material from vojtaholik/good-css (MIT). This paragraph travels with them, is the copy that ships
  with the installed plugin, and must survive any future trim of this changelog:

  ```text
  Copyright (c) 2026 Vojta Holik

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

## [0.4.0] - 2026-10-11

### Added

- Five-layer settings: plugin defaults, the `css_browser_target`, `css_important`, `css_layer` and `css_token_fallback` options, `~/docs/conventions/user-interface.yaml`, the team file `<home>/user-interface.yaml` and the personal `<home>/user-interface.local.yaml`, read through one shared resolver. Every value reports the layer it came from.
- `scripts/detect.mjs --config` prints the resolved settings, and its project report gains the browserslist query, Stylelint and `@eslint/css` config, and the kinds of style files present.
- `/user-interface:setup`: `check` shows each value with its source layer, invalid keys, keys set twice in personal layers, legacy files, whether the personal file is gitignored, and a personal file the main checkout has but this worktree lacks; `apply` writes one key in one layer.

## [0.3.0] - 2026-10-10

### Added

- Web guidance gains a design-time "Motion and interaction" block: interruptible motion, expanding to content height, appearance changes that keep the layout box, layout changes that keep element identity, briefing motion in named terms and numbers, snapping free-drag controls, and shaping corners without clipping focus.

## [0.2.1] - 2026-10-09

### Changed

- Detect's installed-plugin logic moves to `scripts/lib/installed.mjs`, a generated copy shared with
  user-experience; output unchanged.

## [0.2.0] - 2026-10-09

### Changed

- Skill route ids are slash invocations (`/plugin:skill`), and `design` drops the leading slash
  before calling the Skill tool.
- Bare sibling plugin detects resolve to `<name>@<own marketplace>`.
- The own-row pointers are removed from the routing data, which moves to schema `version` 2 (see
  docs/conventions/routing-as-data).

### Added

- Detect resolves its own marketplace. When it cannot, it matches siblings by name and sets `reason`
  (`own marketplace unresolved (<origin>); matched by name`) beside the `installed` list.
- `uncertain`: a per-row map of ids that a same-named third-party plugin may hold. `design` treats
  them as not installed and names them to the user.
- `axe-accessibility` must be qualified with its marketplace before it is confirmed.

## [0.1.3] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.1.2] - 2026-10-04

### Changed

- The terminal and mods references now say the developer-experience guidance decides what a hook
  notice must contain and the hook-observability convention governs how each channel phrases it,
  while this plugin owns its look.

## [0.1.1] - 2026-10-04

### Fixed

- `design` routes to an installed account-bound tool when account-bound tools are on and detect
  reports its reachability as unknown, telling the user they may need to sign in. Before, a `null`
  from detect, which is all it can report for an account, made every such row unroutable.
- The Claude Design rows named a `/design` command that does not exist; they now route to the
  `Artifact` tool's Design and Design System types, confirmed in an interactive session with a
  claude.ai login. Headless sessions do not load that tool, so the rows are skipped there.

### Changed

- `chrome-devtools-mcp` and `playwright` from the official marketplace are confirmed: installed on
  Windows, detected, routed, then uninstalled.
- New deferred routes: Subframe, Google Stitch's MCP server, Pencil (pen.dev), Paper and Brilliant.
- The `account_tools_enabled` description names Claude Design as the one account-bound route tested.

## [0.1.0] - 2026-10-04

### Added

- `design` skill: detects the project's design system and installed design tools, then routes each
  interface concern to the best present source, project first. It keeps to the project's system
  when a request conflicts with it, names the target platform with a fallback when the request
  leaves it open, applies theme-safe color and display-width rules, and hands a user-only skill
  over as its slash command.
- `reference/routing.json` and its schema: 13 interface concerns, this repository's skills ranked
  first, Mac-only and account-bound routes deferred. Rows tested by install and a routed prompt
  are marked `confirmed`. No route follows instructions fetched from a mutable branch.
- `scripts/detect.mjs`: the project's design signals, the installed routes (local-scope installs
  for this project included), and which are reachable.
- Guidance: `reference/principles.md` (working order, heuristics, accessibility floor) and
  `reference/types/` for terminal, mods, web and app. `types/web.md` reads the Web Interface
  Guidelines checklist at a pinned commit, as data.
- `account_tools_enabled` option, "Account-bound tools", default on.
- Evals: 10 cases covering terminal rules, project-first routing, and platform targeting.
