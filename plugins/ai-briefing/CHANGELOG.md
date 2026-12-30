# Changelog

All notable changes to the `ai-briefing` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.0.41] - 2026-12-30

### Changed

- A briefing without a level-2 heading now stops the deck build with a message that names the file and the cause.

## [2.0.40] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`.

## [2.0.39] - 2026-12-26

### Changed

- The build reference's `emit-slides-data.js` examples use the default briefing path, which works from both the staged copy and the source tree.

## [2.0.38] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/plugin-reconfiguration.md`, `lib/view-settings.mjs`.

## [2.0.37] - 2026-12-25

### Changed

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

## [2.0.36] - 2026-12-24

### Changed

- The PPTX footer follows `footerTemplate` from the brand. A `brand.json` value may use `{org}`, `{meeting_n}` and `{date}`; the default footer is unchanged.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- An EXTRAS heading that names robotics now makes EXTRAS slides, and its Robotics HIGH, MED and LOW items are no longer dropped.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [2.0.35] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.0.34] - 2026-12-23

### Changed

- Correct the screenshot file name in the build pipeline reference.

## [2.0.33] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- **bump jszip from 3.10.1 to 3.10.2 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#23043).
  - `jszip` 3.10.1→3.10.2

- Simplify the deck build scripts with shared helpers for opening the deck, embedding the logo and naming theme keys. The validator now starts one browser instead of two. Generated decks look the same.

## [2.0.32] - 2026-12-21

### Changed

- **bump playwright from 1.66.0 to 1.66.1 in /plugins/ai-briefing/skills/generate/output/build in the npm-platform group across 1 directory** (#22695).
  - `playwright` 1.66.0→1.66.1

## [2.0.31] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.0.30] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [2.0.29] - 2026-12-21

### Changed

- Replace `node-pptx-parser` with `jszip` (`ppt/slides/slide*.xml` count) and
  `linkinator` with Node 24 native `fetch()` + `AbortSignal.timeout(8000)` in
  `skills/generate/output/build/validate.js`.

## [2.0.28] - 2026-12-21

### Changed

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [2.0.27] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [2.0.26] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [2.0.25] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

- **bump playwright from 1.65.2 to 1.66.0 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group across 1 directory** (#22411).
  - `playwright` 1.65.2→1.66.0

- **bump unpdf from 2.2.3 to 3.1.0 in /plugins/ai-briefing/skills/generate/output/build** (#22414).

## [2.0.24] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [2.0.23] - 2026-12-16

### Fixed

- `generate` lists the reserved Windows device names and stops on one before it looks for the profile directory.

## [2.0.22] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [2.0.21] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [2.0.20] - 2026-12-15

### Changed

- **`generate`:** the build guide says to re-run an edited deck with `node run.js --skip-emit`, since a full run overwrites the edits.

## [2.0.19] - 2026-12-14

### Fixed

- **Build pipeline names `lib/url-policy.js`'s role.** Its file-table row was empty; it now says the
  module holds the deck-link URL scheme allowlist and the validator's rule for links left out of
  reachability checks.
- **The emit gate resolves bundled logos.** The build-pipeline checkpoint table said the emitter
  fetches logos; it resolves bundled SVGs and never downloads one.
- **Generated `slides-data.js` says how review edits rebuild.** The slide-generation reference and
  the emitted file header said the file must not be hand-edited; they now say to add a provider in
  `PROVIDER_LOGOS` and that review edits rebuild with `node run.js --skip-emit` until the next emit
  overwrites them.

## [2.0.18] - 2026-12-14

### Fixed

- **`generate`: the apolitical filter always applies.** Step 6 drops partisan-only items and keeps industry-wide controversy for every audience; a profile changes only the framing and ranking lens, never the filter.

## [2.0.17] - 2026-12-08

### Fixed

- The generate skill's build and slide references now match the build pipeline: the validator's gate list, slide order and title, the HIGH-slide bullet cap and how overflow splits, how the meeting number is chosen, and rebuilding an edited slides-data.js with --skip-emit.

## [2.0.16] - 2026-12-08

### Changed

- **bump unzipper from 0.12.3 to 0.12.5 in /plugins/ai-briefing/skills/generate/output/build** (#21331).

## [2.0.15] - 2026-12-06

### Changed

- The shared view registry's branding option title is now "Page branding (JSON)", matching the plugins that declare it.

## [2.0.14] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [2.0.13] - 2026-12-05

### Fixed

- `setup apply install-build-deps` now reads its Node.js floor from the build package's `engines.node` instead of a fixed list of majors. It accepts every Node.js at or above that floor, Node.js 25 and 27 included, and fails with a message naming the floor when the running Node.js is below it. The skill and the README now give the same Node.js requirement as the check.

## [2.0.12] - 2026-12-04

### Changed

- **Bump playwright from 1.65.1 to 1.65.2 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#21078).
  - `playwright` 1.65.1→1.65.2

## [2.0.11] - 2026-12-03

### Changed

- **Bump unpdf from 2.2.1 to 2.2.3 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#20598).
  - `unpdf` 2.2.1→2.2.3

## [2.0.10] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.9] - 2026-12-02

### Fixed

- **The briefing build tool pins `glob` 14.0.6**, which fixes the `glob` `ignore`-pattern advisory.

## [2.0.8] - 2026-12-01

### Changed

- **Bump minimatch from 11.0.3 to 11.0.10 in /plugins/ai-briefing/skills/generate/output/build** (#20379).

## [2.0.7] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [2.0.6] - 2026-11-30

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.

## [2.0.5] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.0.4] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.0.3] - 2026-11-28

### Changed

- Trimmed `/ai-briefing:setup` user-invoked frontmatter description (444 -> 143 chars) to a one-line summary without trigger phrasing.

## [2.0.2] - 2026-11-28

### Changed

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

## [1.0.39] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.0.38] - 2026-11-26

### Changed

- `/ai-briefing:setup apply install-build-deps` no longer restates how the plugin cache and Node ESM behave. It states the rule (install nothing into the installed plugin directory, resolve bare packages without `NODE_PATH`) and points at the Claude Code plugin loading reference and the Node.js ESM docs for the details.

## [1.0.37] - 2026-11-24

### Changed

- **Bump node-pptx-parser from 1.0.1 to 1.0.2 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#18635).
  - `node-pptx-parser` 1.0.1→1.0.2

## [1.0.36] - 2026-11-24

### Changed

- The build pipeline reference lists `validate.js`'s gates itself, since the script no longer carries them in a header comment, and says which gates block (exit 1) and which only warn.

## [1.0.35] - 2026-11-23

### Changed

- `setup` gains a `## Next` section naming `/ai-briefing:generate`, per the accepted skill-link table.

## [1.0.34] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [1.0.33] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.0.32] - 2026-11-20

### Fixed

- state the ranking rules the candidate-batch eval case grades

  The generate skill now says that an item the apolitical filter drops is
  counted but never named, that a shipped tool release an engineer can
  install now ranks HIGH even when incremental, that speculation and hype
  are listed at LOW rather than dropped, and that the markdown briefing
  has a cross-provider Legal & regulatory section. The case's two judge
  criteria now say where an item's rank is read, so a summary list or a
  LOW tier under EXTRAS counts as a rank.

## [1.0.31] - 2026-11-20

### Changed

- Build scripts resolve each deck file path through one `deckPath` helper in `lib/paths.js` instead of six hand-joined copies.

## [1.0.30] - 2026-11-19

### Removed

- **generate:** the ranking lens in the audience-defaults reference no longer names specific
  developer tools as examples of items an engineer would use next week.

## [1.0.29] - 2026-11-18

### Changed

- **Bump the npm-minor-patch group in /plugins/ai-briefing/skills/generate/output/build with 2 updates** (#17114).
  - `playwright` 1.65.0→1.65.1
  - `unpdf` 2.1.0→2.2.1

## [1.0.28] - 2026-11-18

### Changed

- The `generate` skill and the README no longer restate what X's terms of service say about crawling and scraping. The skill keeps the rule that no automated X access occurs, states it as this plugin's decision, and points at the terms page ([#16872](https://github.com/melodic-software/claude-code-plugins/issues/16872)).

## [1.0.27] - 2026-11-18

### Changed

- The `generate` skill no longer restates which plugin variables reach a Bash tool command. It keeps the rule to set `CLAUDE_PLUGIN_DATA` from the skill's substituted value, with the reason, and points at the manifest reference's "Where each variable resolves" section ([#16844](https://github.com/melodic-software/claude-code-plugins/issues/16844)).

## [1.0.26] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.0.25] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [1.0.24] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.0.23] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.0.22] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [1.0.21] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [1.0.20] - 2026-11-15

### Changed

- The generate skill's reference docs drop capital-letter emphasis, state the emit step's split
  rule for the HIGH bucket (split past 5 bullets; HIGH items past 7 move to MED), and describe the
  legal cluster with a generic case instead of one past trial.
- The HTML-to-PDF fallback reads the Playwright CLI's PDF command name and flags from its own help
  instead of restating them.

## [1.0.19] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.0.18] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.0.17] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.0.16] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.15] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.14] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.13] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.12] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.11] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- A setup eval case checks that `check` reports a missing `sources.md` as a FAIL routed to `apply` and writes nothing.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- `/ai-briefing:setup check` states that it writes nothing even when the user asks it to create a missing file: it reports the FAIL and routes it to `apply`.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.0.10] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.9] - 2026-11-11

### Changed

- **Bump playwright from 1.64.1 to 1.65.0 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#15330).
  - `playwright` 1.64.1→1.65.0

## [1.0.8] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [1.0.7] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.6] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.0.5] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.0.4] - 2026-11-07

### Changed

- The generate and setup `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Four new cases: `gen-search-archive` (a search over an archived briefing finds the item and starts no collection), `gen-two-weeks-markdown` (a natural two-week ask plans a markdown briefing over about 14 days and runs no slide build), `gen-merge-open-window` (a continued run merges new items into the existing tiers instead of appending a delta section) and `gen-candidate-batch-ranking` (the apolitical filter and the pragmatic ranking over a pre-collected batch). `gen-collected-material` gains graders for source states, the red-flag caveat and the Atlas 2 citation. The retro, bookmark, rendered-view and setup cases are held: each reads or writes the plugin data directory, which an eval run refuses. Both `evals.json` files are deleted; the archive fixture moves to `evals/fixtures/`.

## [1.0.3] - 2026-11-04

### Changed

- The README, `generate` and `setup` text and the setup evals now call the config cascade's
  gitignored `*.local.*` layer the personal override, the marketplace's name for it (#13192).
  Behavior is unchanged.

## [1.0.2] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [1.0.1] - 2026-11-04

### Changed

- **build: Bump unpdf from 1.9.1 to 2.1.0 in /plugins/ai-briefing/skills/generate/output/build** (#13156).

## [1.0.0] - 2026-11-04

### Changed

- The presentation build now requires Node.js 24 or later: setup's preflight accepts Node.js 24.x and 26.x only, and the build package declares `engines.node >=24`, because unpdf 2.x needs Node.js 24 ([#13156](https://github.com/melodic-software/claude-code-plugins/pull/13156)).

## [0.9.19] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [0.9.18] - 2026-11-04

### Fixed

- **The retired `~/.claude/rendered-views.md` notice no longer points at a `medium` option this plugin does not ship.** The shared medium resolver adds "; per user, the `<plugin>` plugin's medium option also works" only for a lane whose plugin ships a `medium` userConfig option, which each lane registration in `lib/view-registry.mjs` now records as `hasMediumOption`. `generate` now prints every notice as the resolver gives it, in place of rewriting that notice by hand.

## [0.9.17] - 2026-11-04

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

- **`/ai-briefing:generate` resolves the view medium through the shared resolver** ([#12722](https://github.com/melodic-software/claude-code-plugins/issues/12722)). It runs `lib/view-settings.mjs resolve --lane ai-briefing:generate` and prints the report line and any notice; it no longer names the retired `~/.claude/rendered-views.md` or `.claude/rendered-views.md` layers. Only `--format` still selects HTML or PPTX.

## [0.9.16] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [0.9.15] - 2026-11-03

### Changed

- Shared medium resolver modules (`view-settings.mjs` and the modules it loads) synced into `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no other change to this plugin.

## [0.9.14] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.9.13] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.9.12] - 2026-11-02

### Changed

- **`/ai-briefing:generate` states that only `--format` selects HTML or PPTX.** No `rendered-views` `medium` layer starts the build, and with no `--format` the summary names the shipped default as the source of the format.

## [0.9.11] - 2026-10-31

### Security

- Override `glob` to 14.0.3 in the generate skill's build tooling, pulling `minimatch` 11.0.3, to fix GHSA-g3hv-75wg-m249 and GHSA-3g3m-2fjr-6pw4.

## [0.9.10] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure ai-briefing@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention.

## [0.9.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.9.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.9.7] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.9.6] - 2026-10-28

### Changed

- **bump unist-util-visit from 5.1.0 to 5.2.0 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#10642).
  - `unist-util-visit` 5.1.0→5.2.0

## [0.9.5] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.9.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.9.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.9.2] - 2026-10-24

### Changed

- **Bump unpdf from 1.9.0 to 1.9.1 in /plugins/ai-briefing/skills/generate/output/build in the npm-minor-patch group** (#9631).
  - `unpdf` 1.9.0→1.9.1

## [0.9.1] - 2026-10-20

### Changed

- **build: Bump linkinator from 7.6.1 to 8.1.0 in /plugins/ai-briefing/skills/generate/output/build** (#8360).

- **build: Bump the npm-minor-patch group across 1 directory with 3 updates** (#8356).
  - `playwright` 1.61.1→1.64.1
  - `unpdf` 1.6.2→1.9.0
  - `zod` 4.4.3→4.6.7

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.9.0] - 2026-10-18

### Added

- `/ai-briefing:generate` gives every source one state in the briefing: `data`, `empty`, or `unreadable` (with the cause). An unreadable source is never shown as a quiet day.
- With no `--since`, each source reads back to its own bookmark under `${CLAUDE_PLUGIN_DATA}/<profile>/bookmarks/`, managed by the new `lib/source-bookmarks.sh`. A bookmark advances only after a full read of its source, so an unreadable or partial read leaves it unchanged. An explicit `--since` keeps the one fixed window and ignores the bookmarks.
- The skill frames fetched pages, feeds, and user URLs as data, reports an embedded instruction instead of following it, and names its three lethal-trifecta legs (private data, untrusted text, an outbound channel) and the leg it cuts: the outbound channel.
- Eval cases for a disabled source, bookmark versus `--since`, and an instruction in a fetched page.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.8.9] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.8.8] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Its `node --version` and `npm --version`
  pre-computed rows were brace groups holding a quoted fallback, which Claude Code's shell
  permission check refuses (`Contains brace with quote character (expansion obfuscation)`); outside
  auto mode that aborts the whole skill with no output. The rows are now
  `node --version 2>/dev/null || echo unavailable` (and the `npm` twin), which render the same value.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.8.7] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.8.6] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.8.5] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.8.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.8.3] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.8.2] - 2026-10-03

### Fixed

- **The slide build keeps its state in ai-briefing's own data directory.** Another plugin's
  SessionStart hook can export its own data directory as `CLAUDE_PLUGIN_DATA` for every Bash call,
  and the build then wrote `slides-data.js`, decks, screenshots and the seen-item registry under
  `<that dir>/<profile>/`. The `generate` launch line now sets `CLAUDE_PLUGIN_DATA` from the
  substituted `${CLAUDE_PLUGIN_DATA}`, the way it already passes `AI_BRIEFING_PROFILE`, so a
  runtime staged by an earlier version also gets the right directory, and `paths.js` uses an
  inherited value only when it names ai-briefing.

## [0.8.1] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.8.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.7.51] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.7.50] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.7.49] - 2026-10-02

### Changed

- **Bump brace-expansion from 5.0.9 to 5.0.12 in /plugins/ai-briefing/skills/generate/output/build** (#5600).

## [0.7.48] - 2026-09-30

### Changed

- Test-only: the suites remove their temporary directories on exit. No behavior change.

## [0.7.47] - 2026-09-29

### Fixed

- **`generate` argument hint lists the `retro` and `search` subcommands again, action first.** The `--since`
  choices shorten to `1d|7d|30d` to stay within the 100-character budget
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)). The duplicate
  `**Arguments.**` paragraph in the skill body is gone; the Arguments table carries the full flag list.
- **A ticket back-reference is removed from a code comment** in `emit-slides-data.js`.

## [0.7.46] - 2026-09-29

### Changed

- **Bump undici from 7.29.0 to 7.30.0 in /plugins/ai-briefing/skills/generate/output/build** (#5197).

## [0.7.45] - 2026-09-28

### Changed

- **Argument hints** on `generate` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.7.44] - 2026-09-28

### Changed

- **`emit-slides-data.js` runs only as the process entrypoint.** Importing it
  does not parse argv or write a deck. A missing briefing still exits 1, and
  `--briefing` plus `--out` writes `slides-data.js`, including the formatted
  meeting window. `lib/window.js` is folded back into `emit-slides-data.js`,
  its only production caller; `test/window.test.js` imports the separator
  matrix from the now import-safe entrypoint (#3421). The entrypoint check
  compares real paths, so a run through a symlinked plugin root still emits.

## [0.7.43] - 2026-09-28

### Security

- The `generate` build pins `image-size` to `^2.0.3` through an npm `overrides` entry, clearing GHSA-5p2g-fcmc-qvqq and GHSA-w3rx-r6r6-pgpr (denial of service through infinite loops in the JXL, HEIF, and ICNS parsers). `pptxgenjs@4.0.1` declares `image-size ^1.2.1` but its distributed build never imports it, so the major bump changes no build behavior.

## [0.7.42] - 2026-09-27

### Changed

- `generate` states three rules in normal register instead of all caps: every bullet renders all its source URLs (`slide-generation.md`), and `meta`/`theme` and the default brand tokens are not redefined per run (`build-pipeline.md`, two sites). The rules are unchanged, and `validate.js` still enforces the URL rule at gate time (#4120).

## [0.7.41] - 2026-09-27

### Fixed

- `generate`'s build pipeline no longer points at "install steps" that `slide-generation.md` "PPTX fallback" never carried: with neither the in-tree pipeline nor a PPTX-generation skill available, it reports the gap and emits markdown only. The unmarked `/ui-ux-pro-max:slides` route in the HTML fallback (`build-pipeline.md`, `slide-generation.md`) now names a slide-layout skill by class, when one is installed (#4119).

## [0.7.40] - 2026-09-27

### Changed

- **`setup` probes `node --version` and `npm --version` at load time.** The build-preflight
  versions run as pre-computed context, so `check` reads two rows instead of making two Bash
  calls. Both probes are pre-approved in `allowed-tools`, since a load-time command that is not
  allowed aborts the skill outside auto mode. `apply install-build-deps` keeps its live guards,
  and a policy-disabled injection falls back to the Bash probe.

## [0.7.39] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.7.38] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.
- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.7.37] - 2026-09-23

### Changed

- `generate` leads its end-of-run report with anything waiting on the user (a missing build
  prerequisite with its setup command, user-supplied X text the run needs) before the counts and
  the output path.

## [0.7.36] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.7.35]

### Changed

- The slide build pipeline no longer declares date-holidays, which nothing imported; the lockfile is regenerated with npm and the pipeline reference lists the remaining dependencies.

## [0.7.34]

### Changed

- Share the host normalizer, dotted-quad and ip-literal helpers in the url policy, merge the section overflow filters in validate and drop two producer-less ignore rules (behavior unchanged).

## [0.7.33]

### Changed

- generate build: emit-slides.js chunks every tier through one cap loop and reads tool labels from the matched tool, parse-briefing.js flattens a nested URL test, build-pptx.js drops single-column ternaries that always resolved the same way, brand-overlay.js and run.js drop unreachable guards, build-client-js.js drops an unused chip query and a dead scroll default, and build-css.js drops an empty ruleset and two selectors no DOM can match. Slide data and deck bytes identical apart from the removed dead source.

## [0.7.32]

### Changed

- **The profile-variable prohibition in `skills/generate/SKILL.md` states its reason and its positive form.** It read only "Never ask the consumer to export the variable globally", a bare prohibition with neither. It now says to set the selection on each launched process and why a global export is the wrong shape: it pins one profile for every session and every other tool on that machine, including runs that asked for a different one. Same rule, no behavior change.

## [0.7.31]

### Changed

- **`setup`: the `apply install-build-deps` runtime stamp is a copied manifest, not a shell redirect.** The step ended by composing `.version` with `printf '%s' "$VER" > .version`, and an `echo`/`printf`/`cat` redirect into a file is the shape a write-gating hook blocks, so the step could not be carried out where such a hook is on. The staged runtime now records its version by copying the plugin manifest to `.plugin-version.json`, which composes no content and needs no gated write; the `check` build-toolchain probe reads the version out of that stamp with `node -p "require(...)"`, which is why the stamp carries a `.json` suffix. Staleness semantics are unchanged: the runtime is rebuilt when its recorded version does not match `plugin.json`.

## [0.7.30]

### Changed

- **Bump `js-yaml` 4.3.1→4.3.2 in the generate output build package** (#4085): a transitive dependency, so the bump lands in `output/build/package-lock.json` and no manifest range moves. The native `node --test` suite, including the `test/url-policy.test.js` SSRF-gate assertions, passes on the new resolution.

## [0.7.29]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.7.28]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.
- **The plugin's prose drops its em dashes.** Eight surfaces were rewritten: this changelog, `skills/setup/SKILL.md`, three `skills/generate/reference/` documents, and the three `skills/generate/evals/fixtures/` samples. Wording only, with no change to any slide order, bucket, filter, or brand default. The fixture separators were checked against `lib/parse-briefing.js` first: it accepts `**Title**: body` as an equal form and strips either separator, so the samples still parse. Three headings changed anchor; nothing linked to them. The released sections corrected in place are 0.7.6, 0.7.5, 0.7.4, 0.7.0, 0.6.3, 0.6.2, 0.5.1, and 0.4.0: their wording changed, their facts did not.
- **The changelog names the module instead of calling it a seam.** The 0.6.3 entry now reads "`lib/url-policy.js` module", which is the concrete thing.

## [0.7.27]

### Changed

- **setup:** eval 3 prompts the contract form `apply install-build-deps` instead of a flag the skill does not accept (prompt-audit follow-up F22).

## [0.7.26]

### Changed

- **generate:** the build-pipeline and slide-generation references now describe the shipped
  pipeline. Dropped the `flair` slide type the Zod schema has no case for, dropped the phantom
  `lib/holidays.js` and `providers.md` pointers, added the build and `lib/` modules the pipeline
  inventory never named, replaced the prev/next and swipe navigation description with the
  sectioned-scroll behavior, pointed the validator gate list at the script's own header instead
  of restating it, replaced the Node 20 requirement and its passed end-of-life trigger with a
  pointer to the setup preflight, dropped step numbers that no longer match the skill, labeled
  the in-repo prerequisites so consumers take the setup path, removed the stale-reference and
  skill-inventory tables, and lowered all-caps emphasis to plain prose.
- **generate:** the audience-defaults reference now names the loading step in words rather than
  by a step number the skill no longer uses. A second pass removed the last two `flair` mentions
  and one `build/shots/` path the first pass left in `build-pipeline.md`.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.7.25]

### Changed

- **`validate.js` computes the deck's `file://` URL once.**
  `pathToFileURL(HTML).href` was evaluated at the main render `goto` and again
  inside the gate-7 responsive loop, once per measured viewport; it is now an
  `HTML_URL` const beside the other path constants. The build suite ran 41 of
  41 before and after.
- **`lib/parse-briefing.js`'s header doc names the meta shape the parser
  actually returns.** It advertised `items_count` and `sources_line`; the
  parser returns `{ meetingNumber, window, sourcesLine }`, which is the shape
  the frozen tests assert against. Comment-only.

## [0.7.24]

### Fixed

- **Two comments in `emit-slides.js` described a layout the deck does not
  render.** Both claimed MED and LOW tiers go two-column above seven items. The
  stylesheet gives `.news-list.compact` `flex-direction: column` with its own
  note that MED stays single-column for prominence over density, the section
  builder applies `compact` to every non-high tier with no count test, and the
  only 7 in the file is the tier-demotion trigger. Two doc comments were
  corrected alongside: the real split caps are 5 and 14, and
  `parseBulletParagraph` returns a `date` its signature omitted.

### Changed

- **Lib tidyings from the repo-wide sweep.** `flattenInline` drops three branches
  its own children fallback already subsumed; `bucketKey` drops an exact-equality
  return subsumed by the prefix test beneath it; two tier loops use
  `Object.entries`/`Object.values` instead of key-plus-index lookup; the brand
  theme schema is built from spreads instead of a mutated object; and `envDir`
  reads its variable once. Behavior was proven by differential execution rather
  than by the suite, which covers little of this: `flattenInline` across 37 mdast
  node types, `bucketKey` across 32,768 brute-forced strings, the schema across
  35 accept and reject cases including error-message text, and three end-to-end
  CLI runs producing byte-identical decks. `envDir` deliberately keeps `||`
  rather than `??`, which would stop a blank-but-set variable falling back to the
  default; that distinction was tested with the wrong version as a control.

## [0.7.23]

### Changed

- **generate:** deck-emitter tidyings from the repo-wide sweep. `build-pptx.js`
  drops two `decorate()` options no call site ever set (both defaulted to true,
  so the footer is now unconditional and the logo test reduces to the data check
  it already depended on), corrects a header that named a fixed output file where
  the emitter writes `ai-meeting-{N}.pptx`, and unwraps a template literal around
  an already-string expression. `build-sections.js` drops an unreachable
  disjunct from a tier guard, leaving the empty-tier early return intact.
  `emit-slides-data.js` names its inline seen-items map build
  `firstSeenDatesByUrl()`. `validate.js` takes a concise arrow body and corrects
  a comment that misnamed the consumer of its `total` field. Emitted output is
  byte-identical: HTML, `slides-data.js`, all 257 PPTX zip entries across both
  logo variants, the PDF text layer and `audit.json` all match before and after,
  with the node:test suite at 41 passed.

## [0.7.22]

### Changed

- **generate:** rename the spoke directory `references/` to `reference/` so it
  matches the fleet majority (#3546).

## [0.7.21]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.7.20]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.7.19]

### Fixed

- **Stop advertising a phantom `*.local.*` overlay (#3580).** Setup no longer recommends
  `.claude/ai-briefing/**/*.local.*` (and does not switch that recommendation to the
  recursive `.claude/**/*.local.*` line). `sources.md`, `audience.md`, and `brand.json`
  are team-tracked profile files. Named profile selection (`--profile` /
  `active_profile` / `.claude/ai-briefing/<name>/`) is not a config-cascade overlay
  layer. This surface is team-only; there is no local overlay to gitignore or resolve.

## [0.7.18]

### Changed

- `setup` (and the README/reference docs) now recommend config-cascade's mandated recursive `.claude/**/*.local.*` gitignore line for personal overlays instead of a narrow or bespoke spelling (#3582, customization-consistency Phase 1a).

## [0.7.17]

### Changed

- **Build-package internal surface tightened.** Dead `BUILD_DIR` export and
  internal-only `SKILL_ROOT`/`DEFAULT_CONFIG_DIR` unexported in `lib/paths.js`;
  `Slide`/`Meta`/`Theme`/`ProviderLogos`/`Deck` unexported in `lib/schema.js`
  (`validateDeck` remains the module's API); dead `export` dropped from
  `groupSections` in `build-sections.js`. A repo-wide consumer sweep found no
  importer of any removed name. `lib/emit-slides.js` hoists the MED/LOW split
  threshold into the `MAX_MED` constant it already defined and fixes a comment
  naming a nonexistent constant; `lib/parse-briefing.js` relocates a stranded
  doc comment onto the function it describes. Emitted deck bytes unchanged;
  the SSRF gate (`lib/url-policy.js`) untouched; suite 41/41.

## [0.7.16]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/generate/references/build-pipeline.md`, `skills/generate/references/slide-generation.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.7.15]

### Changed

- **Comment-residue cleanup (`/code-tidying:audit-comment-residue`).** History narration, plan/session references, and stale back-references in code comments rewritten as present-tense rationale or removed. Comment-only, no behavior change.

## [0.7.14]

### Changed

- **Comment triage pass (`/code-tidying:dissolve-comments`).** Removed zero-information comments
  in the `generate` skill's build pipeline (`run.js`, `emit-slides-data.js`, `lib/emit-slides.js`,
  `validate.js`): flow narration and call-site labels that restated the adjacent code. No behavior
  change.

## [0.7.13]

### Fixed

- **ASCII `->` window headers rendered a nonsense date range on the slides (#3364).**
  `emit-slides-data.js` parsed the briefing header window with
  `([0-9T:Z\-]+)\s*[→-]+\s*([0-9T:Z\-]+)`. That separator class matches `-` but not `>`, so
  on the ASCII spelling the engine backtracked and satisfied the split INSIDE the first
  timestamp: `2026-04-24T19:00:00Z -> 2026-05-05T20:30:00Z` parsed as `2026-04` and
  `24T19:00:00Z`, and `formatWindow` rendered garbage. The parse now anchors each endpoint on
  a full `YYYY-MM-DD` shape, which makes the mid-timestamp split structurally impossible
  rather than dependent on backtracking order, and accepts `→`, `->`, an en/em dash, and a
  bare hyphen as separators. Parsing and rendering moved to `lib/window.js` so they are unit
  testable; `emit-slides-data.js` runs `main()` on import and could not be exercised directly.

## [0.7.12]

### Changed

- **Long reference files carry a `## Contents` index.** 1 reference file in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.7.11]

### Changed

- **`generate`'s trailing `## References` list is a `Reference index. Load on demand` table.** Each
  row states the load condition rather than only the spoke's contents, so a reading agent can
  decide whether to spend the context without opening the file. The index also named a `--format`
  value the skill does not accept (`pptx`, which is an artifact of the `slides` path, not a flag
  value); it now names the real ones. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.7.10]

### Changed

- **generate: four run invariants now live in `SKILL.md` (docs-hygiene repo sweep, L1-derivability).**
  `## Default run` step 3 sets an explicit timeout on every outbound request and keeps partial
  failures visible. Step 7 requires every requested provider bucket to appear in the markdown
  briefing even when the window produced no items for it, orders the seen-item registry write
  after successful markdown emission, and states that re-running the same window is idempotent by
  the same normalized event identity step 5 deduplicates on. Three of the four existed only in
  `context/execution-flow.md`, which nothing loaded, so the behavior they describe was unreachable
  doctrine. The fourth was half-present: `SKILL.md` already said partial collection stays visible,
  but not that outbound requests carry an explicit timeout.

### Removed

- **generate: `context/execution-flow.md`.** A second, unsynchronized copy of the run procedure
  that no routing table, reference list, or script cited, and that no gate compared against
  `SKILL.md`. A fresh-context spot-test found four rules with no counterpart anywhere in the skill;
  those were folded into `SKILL.md` before the file went, and the rest was already stated there.
  The `context/` directory held nothing else and was removed with it.

## [0.7.9]

### Changed

- **Behavior-preserving simplification pass (repo-wide batch-simplify).** Removed the dead
  `collectLinks()` helper from `output/build/lib/parse-briefing.js` (defined, never called);
  removed a false sentence from `output/build/lib/emit-slides.js`'s `balanceTiers` doc comment
  that described a nonexistent explicit-tier-marker override; deduplicated `output/build/validate.js`'s
  twice-inlined render-settle and section-overflow-scan snippets into shared `settleRender` and
  `collectSectionOverflows` helpers passed to `page.evaluate`, and corrected its stale
  `Screenshots:` summary line to name the `section-*.png` / `responsive-*.png` files it actually
  writes. No artifact bytes, exit codes, or contracts changed; suite 35/35 green, plus an
  independent refutation pass with a live Playwright smoke of the serialized helpers.

## [0.7.8]

### Changed

- **Instruction-surface de-slop (#2891, ai-briefing cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.
  The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.7.7]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.7.6]

### Added

- **`generate`: assert the link-skip predicate is wired, not merely truthy (#3110).**
  Gate 4 hands `shouldSkipLinkCheck` to linkinator's `linksToSkip`, which awaits
  it. A predicate resolving to something merely truthy, or answering the same way
  for every input, would make linkinator skip every URL and the validator report
  success having checked nothing, and no existing test distinguished "checked
  and passed" from "skipped everything and passed". The suite now asserts strict
  boolean resolution and that the verdicts differ by input.

### Changed

- **`generate`: the IPv4 registry claim is dated (#3110).** `url-policy.js`
  described its non-global IPv4 block list as "complete against the registry";
  IANA can add a row, so the comment now names the date the registry was
  fetched. Comment only, no behavior change.

## [0.7.5]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

## [0.7.4]

### Changed

- **`generate`: the two external-renderer fallbacks name the Skill tool (#3002).** In
  `references/slide-generation.md`, the `/document-skills:pptx` and
  `/frontend-design:frontend-design` invocations now say "via the Skill tool". Wording only. The
  in-tree-builder-first order and the presence gates are unchanged. Follows the invocation-mode
  rubric's cross-skill phrasing rule, now unconditional after the fleet sweep.

## [0.7.3]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.7.2]

### Added

- **`generate` gains a public test entry surface (#2701).** The new `scripts/run-tests.sh` facade
  (`install`/`test`/`all`) delegates into the private `output/build/` npm package; CI and repo
  docs now invoke the facade instead of running npm directly inside the private subdirectory.
  The build package itself is unchanged.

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

## [0.6.3]

### Security

- **Source-URL schemes are allowlisted at every deck sink.** A shared
  `lib/url-policy.js` module now exposes `isAllowedUrlScheme`, reused at schema
  validation and at each href/hyperlink sink. `http:`, `https:`, `mailto:`, and
  `tel:` are preserved and continue to render as working links. Those are the
  schemes a legitimate briefing may contain, and they are inert at every sink.
  **Every other scheme is now rejected**: the `javascript:`, `data:`, and `file:` attack vectors that
  could inject script into the HTML deck or embed a local-file hyperlink in the
  PPTX, and, as deliberate fail-closed hardening, rarer schemes such as `ftp:`
  that the previous permissive `z.string().url()` accepted. Two layers: the Zod
  schema hard-fails a deck containing a disallowed scheme (loud fail-closed on an
  attack indicator), and the HTML and PPTX builders drop the individual unsafe
  link (defense-in-depth on the `--skip-emit` rebuild path).
- **Link-reachability checks refuse non-global hosts (SSRF guard).**
  `shouldSkipLinkCheck` now skips URLs whose literal host falls in any
  non-global block of the IANA special-purpose registries, not just RFC1918:
  loopback, private, link-local, shared address space (CGN), benchmarking,
  documentation TEST-NETs, IETF protocol assignments, multicast, and reserved
  (127/8, 10/8, 100.64/10, 172.16/12, 192.168/16, 169.254/16, 0/8, 192.0.0/24,
  192.0.2/24, 198.18/15, 198.51.100/24, 203.0.113/24, 192.88.99/24 deprecated
  6to4 relay anycast, 224/4, 240/4,
  `localhost`/`*.localhost`). The IPv4 list is complete against the registry;
  the only rows omitted are those it marks globally reachable (the AS112, AMT,
  PCP and TURN anycast assignments). A deny list is the correct shape for IPv4,
  unlike IPv6 below: global unicast is not one prefix but 1.0.0.0 through
  223.255.255.255 minus the carve-outs, so the two ends are handled by range and
  the middle needs the registry's blocks enumerated either way. Matching relies
  on WHATWG URL canonicalization of
  decimal/hex/octal/integer IPv4. IPv6 is judged by ALLOWLIST rather than by an
  enumerated deny list: only globally reachable unicast space (`2000::/3`)
  survives, and the IANA IPv6 Special-Purpose Address Registry's non-global
  blocks inside it are carved back out (`2001::/23` IETF protocol assignments:
  Teredo, benchmarking `2001:2::/48`, ORCHIDv2, AMT and the anycast singletons,
  plus `2001:db8::/32` and `3fff::/20` documentation and `2002::/16` 6to4, which
  wraps an arbitrary IPv4 tunnel endpoint). So `::`/`::1`, `fc00::/7`,
  `fe80::/10`, `ff00::/8`, `100::/64`, `100:0:0:1::/64`, `5f00::/16` and every
  unassigned or newly registered block are refused by default rather than read
  as public, closing the class of bypass a deny list reopens each time a
  prefix nobody enumerated turns out to be routable. RFC 8215's local-use
  translation prefix `64:ff9b:1::/48` is refused outright, while IPv4-mapped and
  NAT64 `64:ff9b::/96` forms are judged by their embedded IPv4 address. Literal
  parsing also accepts RFC 4291 form 3 (a trailing dotted quad), which a
  resolver can answer with and which reading as hex silently misread
  (`192.168.1.1` as `0x192`). A DNS-name
  host is additionally resolved at gate time (every A/AAAA record) and refused
  when ANY resolved address is non-global, so a hostname whose record points
  at, e.g., the cloud metadata address is never handed to the checker; an
  unresolvable or unreadable answer fails closed. Residual: the checker
  performs its own resolution at fetch time, so a rebind between this gate and
  the fetch, or a redirect hop to a private target inside the checker, remains
  outside this gate.

## [0.6.2]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin. This is the same
  fix applied to the other affected plugins in this release wave.

## [0.6.1]

### Changed

- **Setup now documents how to change `active_profile`, not only how it is read.** The skill
  resolved the key and reported the profile path, but named no route to a different stored value,
  so a consumer whose configured profile was wrong for the repository had nothing to act on and the
  `--profile` override looked like the only lever. `check` step 1 now names all three: the
  interactive `/plugin configure ai-briefing` flow, which is the only surface that changes the
  stored value; the headless `--config` path, with the caveat that it seeds on a fresh install only
  and is ignored once installed, so reconfiguring headlessly is uninstall-then-reinstall; and the
  per-run `--profile` for a one-off that should not touch stored config. This skill still never
  writes `pluginConfigs`.

## [0.6.0]

### Changed

- **Setup adopts the uniform `check` / `apply` contract.** The read-only `check`
  action verifies the resolved profile, `sources.md`, optional overlays, and the
  build-toolchain state (PASS/FAIL/INFO); `apply` scaffolds the profile. The
  verify-plus-install fusion behind `--with-build-deps` is split into an explicit
  `apply install-build-deps` subaction that runs the same locked build-toolchain
  install flow unchanged. `--profile <name>` still selects the profile for either
  action. README invocation references updated to the subaction.

## [0.5.2]

### Changed

- **Freshness rider on the Playwright environment matrix** (fleet conformance
  wave: volatile platform facts carry a verified-date + official link). The
  README matrix is dated and re-verified against Playwright's system
  requirements; the setup skill no longer restates the version matrix and
  defers to the linked page as authoritative.

## [0.5.1]

### Changed

- README states the POSIX-shell requirement of the `setup --with-build-deps`
  install step with its Windows path (Git Bash; the script's platform gate
  already accepts MINGW/MSYS/CYGWIN), part of the cross-platform declaration wave. The
  Node build pipeline is unchanged and remains shell-free.

## [0.5.0]

### Changed

- Renamed the `ai-briefing` skill → `generate`. Update any `/ai-briefing:ai-briefing` invocations to
  `/ai-briefing:generate`; the plugin ID (`ai-briefing`) is unchanged, only the skill's leaf name
  moved. `scripts/validate-plugin-contracts.mjs` retargeted to `skills/generate` for its
  active-profile and build-root checks.

## [0.4.0]

### Added

- Engine behavioral evals in `skills/ai-briefing/evals/evals.json`, covering: `retro` action
  routing and per-item acted/noted/skipped scoring against an archived briefing; `search`
  action full-text matching across archives; markdown-only output when `--format slides`/`html`
  is not explicitly requested; merge-not-append behavior when folding newly collected items into
  an already-open briefing window; the apolitical filter, pragmatic-use ranking lens, and
  profile-provided impact-lens annotation (via `references/audience-defaults.md`); and graceful,
  visibly-surfaced degradation when an optional collection source is unreachable, without
  aborting the run.
- Three supporting fixtures under `skills/ai-briefing/evals/fixtures/`: `archive-sample.md`,
  `open-window-sample.md`, and `candidate-items-sample.md`: neutral, synthetic AI-industry
  content with no real company, person, or consumer-specific references.
