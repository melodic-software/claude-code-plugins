# Changelog

All notable changes to the `event-storming` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.11.36] - 2026-12-30

### Changed

- The Miro MCP server is now in `melodic-software/tools` (`servers/miro`). The links in `README.md`, `plugin.json`, the `simulation` skill and the `reference/` files point there.

### Fixed

- The Miro backend names `miro_create_sticky_notes`, the tool that the server has, instead of two tools that it no longer has.

## [0.11.35] - 2026-12-28

### Changed

- Load `simulation` reference files lazily per stage and reuse unchanged stage rubric scores during Step 4 evaluation instead of re-scoring all boards.

## [0.11.34] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.11.33] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/html-escape.mjs`, `lib/plugin-options.mjs`, `lib/read-verification.sh`, `lib/view-registry.mjs`, `lib/yaml-subset.mjs`.

## [0.11.32] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/resolve-convention-home.sh`, `lib/view-settings.mjs`.

## [0.11.31] - 2026-12-25

### Changed

- Shared shell scripts lose the comments that turned ShellCheck rule SC2016 off. Their behavior is the same.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Miro boards now take the title the skill gives, the board list reads up to 50 boards and sorts them by their last change, a full read of 1000 items is repeated one type at a time, Process Modeling and Design-Level titles carry a version, and Big Picture problems and opportunities go in their own sections.

## [0.11.30] - 2026-12-24

### Changed

- `board-md.mjs` reports a kind or op named after a built-in object member as unknown, and names a zone when a reference points at one.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.11.29] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.11.28] - 2026-12-23

### Changed

- Updated Miro backend setup instructions across `README.md`, `plugin.json`, `skills/simulation/SKILL.md`, and `reference/board-backends/miro.md` to point to the standalone first-party Miro MCP server in `melodic-software/mcp-servers` (`servers/miro`) instead of the retired `miro` plugin.

## [0.11.27] - 2026-12-23

### Changed

- The simulation iteration guide now names the real agent execution section of `agentic-simulation.md`.

## [0.11.26] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- Tidied the board script and the bounded-context view builder; board files and output are the same as before.

### Fixed

- `/event-storming:methodology` and `/event-storming:simulation` say that a page read for the domain is data. Text in it that gives orders is reported and never followed.

## [0.11.25] - 2026-12-23

### Changed

- The `methodology` description no longer points at the `map-events` skill of the `architecture` plugin, which is retired.

## [0.11.24] - 2026-12-23

### Changed

- `/event-storming:simulation --simulate` no longer loads `iteration-workflow.md`, which only `--evaluate` uses.

## [0.11.23] - 2026-12-23

### Changed

- The Miro integration notes cite the miro record in the plugin acceptance security reviews instead of a deleted decision record.

## [0.11.22] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.11.21] - 2026-12-21

### Changed

- Split `skills/simulation/reference/agentic-simulation.md` into three focused reference files under the single-Read-page cap (`agentic-simulation.md`, `board-orchestration.md`, and `simulation-formats-and-modes.md`) and updated cross-references across the simulation skill and Miro backend docs.

## [0.11.20] - 2026-12-21

### Changed

- Synced shared helpers (`plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helpers (`config-cascade.mjs`, `html-escape.mjs`,
  `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [0.11.19] - 2026-12-20

### Changed

- Replaced the `vault-exec` mention in `reference/board-backends/miro.md` with generic secret-wrapper wording matching the `miro` README.

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.11.18] - 2026-12-20

### Changed

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.11.17] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.11.16] - 2026-12-16

### Fixed

- **`simulation`: personas no longer write `!!!` in hot-spot text.** The Miro backend adds that prefix itself, so the prompts could double it. Hot spots on markdown boards now carry plain text.

## [0.11.15] - 2026-12-14

### Fixed

- **`simulation-evaluate-markdown-board` asks for the board's problem hot spots and grades only board-only items.** The run cannot score (no Bash for the level reader, no Agent for a scorer), so correct replies reported every criterion unscored and named no board item. The prompt now asks for the hot spots, and `cites-board` matches only items absent from the plugin's reference text (Chargeback Filed, Course Went Live, the signup-or-course-access divergence).

## [0.11.14] - 2026-12-14

### Fixed

- **`methodology`: the eight-option goal question is asked in the reply.** It has more options than one `AskUserQuestion` question takes.

## [0.11.13] - 2026-12-14

### Changed

- **`simulation`: the agent prompt template puts domain research in a `<domain_context>` tag**, and the per-agent prompt checklist gains a tagged-inputs item.

## [0.11.12] - 2026-12-13

### Changed

- **`simulation`: no per-phase methodology self-review.** The facilitator no longer re-checks each phase against the methodology references while the workshop runs. Only `--simulate` runs the post-simulation retrospective afterward. Its "Source Fidelity" per-phase comparison with Brandolini's chapters runs only when you supply a copy of the book. Without the book, the retrospective still asks which building blocks from `notation-and-building-blocks.md` went unused and whether Brandolini would recognize the run as his method. At `standard` or `strict` verification, the fresh-context rubric scorer also grades the finished board. No other mode, and no `--simulate` run without the book, now compares each phase with the method.

## [0.11.11] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.11.10] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.11.9] - 2026-12-08

### Fixed

- The simulation and its Miro and markdown backend guides now agree with each other and with the tools. On Miro, a kind change that changes shape is a delete and re-create; the legend frame fits all 12 Big Picture types; the only frame is the legend; and a missing Node stops the run instead of silently rendering in the reply. The evaluation rubric checks kinds and `by`, not Miro colors or name prefixes. Board-derived JSON for the bounded-context view goes through a file, not a heredoc.
- The simulation's Step 4 now points at Round-Based Orchestration instead of offering three format options and a phase guide that disagreed with it, and Round 1 no longer prescribes hermit agents. The beneficiary persona still comes first.

## [0.11.8] - 2026-12-07

### Fixed

- Add fenced-code language identifiers (MD040) and replace emphasis-as-heading lines (MD036) across plugin markdown so standards can re-enable MD025, MD036, and MD040.

## [0.11.7] - 2026-12-06

### Changed

- The rendered-view branding option now reads "Page branding (JSON)" in /config, short enough to show in full.

## [0.11.6] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [0.11.5] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.11.4] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.11.3] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.11.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.11.1] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt; no behavior change.

## [0.11.0] - 2026-11-28

### Added

- Adopt the shared rendered-views token layer (`reference/html-tokens.css`), `lib/view-settings.mjs`, and branding overrides (palette, type stacks, logo slot, and `branding` `userConfig` option) in the bounded-context HTML view.

## [0.10.3] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions across both `event-storming` skills (1,219 -> 696 chars, -523 / -42.9%): `methodology` (564 -> 348) and `simulation` (655 -> 348), while preserving all three workshop formats, all ten simulation action modes, markdown/Miro backends, and sibling exclusions. The `simulation` Miro trigger is scoped to EventStorming (`'Miro EventStorming'`), so a plain Miro board request does not match it.

## [0.10.2] - 2026-11-27

### Fixed

- Exclude validated `<style>` bodies without raw `<` from the HTML text escaping scan in shared `html-escape.mjs` and `view-builder.mjs` so quoted CSS font stacks, attribute selectors and child combinators pass validation.

## [0.10.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.10.0] - 2026-11-26

### Changed

- Shared `html-escape.mjs` synced: the report validator admits a base64 `data:` URL in two places only, a PNG or JPEG as the `.rv-logo` rule's one `background-image`, and a WOFF2, WOFF, TTF or OTF font inside `@font-face`. Every other `url(`, scheme and URL-bearing attribute is still refused. Pages built today look the same; no other change to this plugin.

## [0.9.9] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.9.8] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.9.7] - 2026-11-24

### Changed

- The markdown board script validates version and personas, and trims blank lines, through one shared helper each.

## [0.9.6] - 2026-11-21

### Fixed

- The simulation skill and its references, the quoted Brandolini passage included, spell the
  persona zone GRAY and the word gray in American English. In-place correction to the released
  0.6.13 entry about the zone's corrective prompt: it now spells the zone GRAY.

## [0.9.5] - 2026-11-20

### Fixed

- The Miro board backend reference points its OAuth scope link at Miro's Permission scopes page and its board sharing link at the Create board reference, replacing two links whose anchors on the REST API reference guide no longer exist.

## [0.9.4] - 2026-11-19

### Changed

- The Design-Level reference's architecture table no longer gives the C#-style `ICommand<T>` and
  `IQuery<T>` interface names as examples for commands and queries. It still says to use the
  project's own base types.

## [0.9.3] - 2026-11-19

### Fixed

- A simulation on the markdown backend no longer runs shell commands before its first reply: the
  board directory and the backend check resolve just before the first board write, and the first
  reply names markdown as the default and `docs/event-storming` as the board directory.

## [0.9.2] - 2026-11-18

### Changed

- The Miro backend reference drops the restated sticky height from its spacing and legend-frame rules and points at Miro's Create frame page for the frame position origin; the spacing values stay as they are.
- The methodology skill drops the written-percentage figure for Design-Level, the simulation evaluation drops its "Book %" column and defines its coverage footnote once, and the simulation skill gives the reason it reads run state with the Read tool rather than a shell.

## [0.9.1] - 2026-11-18

### Fixed

- A board write that fails no longer leaves a temp file beside the board, a temp file left by a killed run no longer blocks a later write, and rewriting a board keeps its file mode.

## [0.9.0] - 2026-11-18

### Added

- Boards sit behind named board operations (`reference/board-operations.md`) with two backends: markdown, the default, and Miro (`reference/board-backends/`). A run picks its backend from a `--backend markdown|miro` argument, then the board it is given (a Miro board URL or a `.md` path), then the new `board_backend` option, then markdown. When the chosen backend is not available the run stops and offers the routes; it never switches backends on its own.
- Markdown boards: one file per board under the team file's new `board_dir` key (default `docs/event-storming`), one folder per session. The skill writes them only through the tested `scripts/board-md.mjs` (`new`, `apply`, `check`, `parse`) and never commits them; people edit them by hand. Board text is escaped and never read back as structure.
- Only the facilitator writes to a board; persona agents read it and return their stickies as data.
- Eval cases `simulation-default-markdown` (renamed from `simulation-miro-absent`), `simulation-backend-miro-unavailable` and `simulation-evaluate-markdown-board`.

### Changed

- **Breaking:** enabling the `miro` plugin no longer puts runs on a Miro board. Set `board_backend` to `miro`, pass `--backend miro`, or give the run a Miro board URL to keep using Miro.
- **Breaking:** the plugin now needs Claude Code v2.1.271 or later, because the `board_backend` option limits its value with `options`; earlier versions cannot load the plugin.
- The Miro reference moves to `reference/board-backends/miro.md` and now holds every Miro tool name, color and coordinate; the skills name operations only.
- Run-state entries record each board as `{backend, ref}`; an older entry with a bare URL reads as a Miro board.

## [0.8.4] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.8.3] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.8.2] - 2026-11-15

### Changed

- The simulation references settle counts that disagreed between files (personas, events per persona, focal moments, legend size, sticky spacing) and use a random temp directory for the extracted book.
- The methodology skill uses the notation table's colors throughout, drops a fixed search quota, and names the run-state file the iteration workflow actually writes.

## [0.8.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.8.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.7.11] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.7.10] - 2026-11-12

### Fixed

- Corrected stated facts that had gone stale or were wrong, each checked against its current source.

## [0.7.9] - 2026-11-11

### Changed

- The Miro gates no longer spell out the MCP tool prefixes, and the session-archive and persona
  notes no longer restate Claude Code behavior: each links the upstream section to read live. The
  plugin-data link points at the section's current anchor. The simulation guide's persona
  template, temporal-milestone and value-round lines now use the board's declared colors (red hot
  spots, dark_green milestones, pink value destroyed). No behavior change.

## [0.7.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.7.7] - 2026-11-10

### Changed

- Glossary graduation delegates to `/domain-driven-design:ubiquitous-language curate`, the renamed glossary skill.

## [0.7.6] - 2026-11-09

### Changed

- Simplified the shared HTML escape helper without changing its output.

## [0.7.5] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.7.4] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.7.3] - 2026-11-08

### Changed

- The README and the Miro integration reference point at the marketplace's miro trust record, in `docs/adr/0093-record-plugin-acceptance-security-reviews.md`, and its MCP carry verdict, `docs/adr/0092-carry-only-the-miro-mcp-server-in-a-plugin.md`.

## [0.7.2] - 2026-11-06

### Changed

- The methodology and simulation `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Thirteen of the seventeen legacy cases become thirteen new cases: `methodology-whole-domain-start` (whole-domain discovery starts broad with Big Picture and names both the facilitation and the simulation paths), `methodology-run-request-routes` (a request to run an agentic simulation routes to `/event-storming:simulation` and places no stickies), `methodology-bare-skips-boards` (with no Miro, board discovery is skipped without an error and the goal question is asked), `methodology-brandolini-wins-conflict` (a practitioner ordering is an enrichment and Brandolini's order stands), `methodology-notation-slash` (`--notation` gives the color mapping without the discovery questions), `methodology-unsure-asks-first` (an unsure user gets clarifying questions, not a format), `simulation-markdown-big-picture-first` (a structured-markdown plan opens with Big Picture and 4 to 7 personas), `simulation-board-url-needs-miro` (a board URL needs Miro and does not degrade to markdown), `simulation-no-auto-advance` (after Big Picture the user picks the next context), `simulation-state-under-plugin-data` (run state goes under the plugin data directory, never the install directory or the project), `simulation-default-domain` (`--simulate` alone defaults to Developer Conference and offers the markdown path), `simulation-design-level-needs-pm` (Design-Level looks up the run history, offers `--process-model` first and fabricates no model) and `simulation-discover-bcs-export` (a supplied board export gets the six-heuristic table with evidence, short names, the Enrollment divergence and the refund winner as the next target, with no Miro ask). `simulation-miro-absent` gains graders for the markdown path as the default, the install-Miro alternative and no claimed stickies. The board export fixture moves to `evals/fixtures/`. Not measured: three legacy cases (two need a live Miro server, one delegates to another plugin's skill), the live-board path of the simulate case, the Design-Level case's report that no Process Modeling board exists (simulation 7 expectation 2's positive half, `surfaces-missing-prereq`), which the run cannot check because it cannot read the plugin data directory, and the unsure user's recommendation once they answer, which needs a second turn. Both `evals.json` files are deleted.

## [0.7.1] - 2026-11-06

### Fixed

- run simulation's level read and store reads as single, absolute calls

  read-verification.sh runs alone as its own Bash call, and the run-state
  store and reference files are read with the Read tool, so no command
  chains a cd into the skill with a listing of the plugin data directory.

## [0.7.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/event-storming.yaml`, read from the default branch by `lib/read-verification.sh` and validated by `schemas/event-storming.schema.json`. Under `light` and `off`, the skill dispatches no scorer, records `verification: skipped (<level>)`, leaves every criterion `unscored` and makes no version comparison.

### Changed

- `/event-storming:simulation` no longer scores the boards it just ran: every rubric score (Big Picture, Process Modeling, Design-Level and `--evaluate`) comes from a fresh-context subagent given the board export (or the structured-markdown artifact), the round transcripts and the rubric, per `simulation-evaluation.md` "How to Run an Evaluation", step 3.

## [0.6.27] - 2026-11-03

### Changed

- **simulation skill** and its Miro integration reference: the passages that restated Claude Code or Miro documentation now point at the live upstream section with an as-of date and a recheck trigger. The removed passages covered tool-name prefixes, plugin data and root directories, the hosted server's tools, token scopes, the 16-color table, sticky geometry and coordinate origin, `parent_id` positioning, and the REST sharing-policy shape. The color mapping, spacing decisions and sharing workflow are unchanged (#12693).

## [0.6.26] - 2026-11-01

### Added

- Frozen description-trigger probes for `methodology` and `simulation` under `probes/` ([#6580](https://github.com/melodic-software/claude-code-plugins/issues/6580)).

### Changed

- The `methodology` description is shorter and names its siblings: `/event-storming:simulation` for an AI-simulated workshop, `/planning:design` for types and module boundaries, and `/architecture:map-events` for message topology read from code. In held-out trigger probes on Opus, positive queries fired in 19 of 24 runs (16 of 24 before), with no false fires on 24 negative runs. The `simulation` description is unchanged.

## [0.6.25] - 2026-10-13

### Changed

- The Miro availability gates and setup steps stop restating the MCP tool-name prefix format and how Claude Code stores a sensitive plugin option; they keep our decisions and point at the live sections with an as-of date and recheck trigger.

## [0.6.24] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.6.23] - 2026-10-04

### Changed

- **`/event-storming:methodology` names `/planning:design module` as a successor ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** Once aggregates and boundaries are found, the module design goes to `/planning:design`; running the workshop still goes to `/event-storming:simulation`.

## [0.6.22] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.6.21] - 2026-10-02

### Security

- The `simulation` bounded-context HTML view (`--discover-bcs`) is built by a checked-in builder
  (`skills/simulation/scripts/build-bc-view.mjs`) that escapes every board-derived field through
  the rendered-views escape helper, now carried at `lib/html-escape.mjs`, and stamps the generator
  marker. The page has no script, and hostile sticky text renders as text.
  `build-bc-view.mjs --check <file>` flags a page that bypassed the builder.

## [0.6.20] - 2026-10-02

### Fixed

- The `simulation` `argument-hint` uses Claude Code's official bracket notation: it lists the
  actions the skill accepts.

## [0.6.19] - 2026-09-29

### Fixed

- `simulation`'s argument hint no longer lists only five of its ten modes
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)). The hint is now
  `[--<mode>] [domain|board]`, and the body Arguments line names all ten modes once and states
  which take a domain, a board URL or bounded-context name (`--process-model`, `--design-level`),
  a board URL (`--value`, `--crc`, `--discover-bcs`), or nothing.
- `simulation`'s agentic-simulation reference states the role-vocabulary corrective prompt in normal
  register, not capitals
  ([#4120](https://github.com/melodic-software/claude-code-plugins/issues/4120)). The rule is
  unchanged.

## [0.6.18] - 2026-09-28

### Changed

- **Argument hints** on `simulation` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.6.17] - 2026-09-27

### Changed

- `simulation`'s agentic-simulation reference states five rules in normal register: corrective instructions in every agent prompt, the Behavioral Rules heading, the beneficiary persona coming first, the sticky-note content rules heading, and the no-emoji rule. Every rule is unchanged (#4120).

## [0.6.16] - 2026-09-25

### Changed

- Prompt audit for Claude Fable 5.1 and Opus 5.5: removed dated prompt patterns (history narration, migration-relative phrasing, stale references, stacked emphasis) from model-read reference text. Behavior and contracts are unchanged.

## [0.6.15] - 2026-09-23

### Changed

- **The Structured Thinking corrective prompt asks for output order, not for no planning.** On
  models whose thinking is always on, "do not plan" cannot be followed; the prompt now asks
  personas to decide no categories up front and leave the whole unsorted, while related events may
  still cluster as correction #4 asks; ordering and categorizing stay with Enforce Timeline.
- **Facilitator re-prompts re-send the specific violated correction with its reason**, instead of
  escalating to "stronger corrections", which over-applies on current models.

## [0.6.14] - 2026-09-23

### Fixed

- **The Miro availability gates in `methodology` and `simulation` detect a directly configured
  Miro server.** They match the Miro-specific tool names (`…__miro_list_boards`,
  `…__miro_create_board`) under either the plugin-provided `mcp__plugin_miro_<server>__` prefix or
  a user- or project-scope `mcp__<server>__` prefix, so the miro README's opt-in `vault-exec`
  override no longer reads as Miro absent
  ([#4380](https://github.com/melodic-software/claude-code-plugins/issues/4380)). One eval per
  skill covers the user-scope prefix.

## [0.6.13] - 2026-09-23

### Changed

- The simulation's GRAY-zone corrective prompt tells personas not to research or double-check
  their stale events, replacing a "think carefully" phrasing that steered reasoning depth.

## [0.6.12] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.6.11]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.10]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (the README, this changelog, the methodology skill body and its five references, and the
  simulation references) are rewritten as a comma, a period, a colon where a definition or list
  follows, or a restructured sentence. Headings that carried one take the colon or comma form, and
  each file's own Contents list follows. No workshop phase, sticky color, notation rule, Miro
  coordinate, or evaluation criterion changed.
- **Two Brandolini quotations keep their em dashes** inside ignore markers naming the source, since
  the dashes are his. The `remote-eventstorming.md` pull-quote instead moves its attribution to the
  front of the line rather than leaving a dangling dash.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside `[0.6.3]`, `[0.6.0]`, and `[0.5.3]`. Wording only; every entry's facts are unchanged.

## [0.6.9]

### Added

- **`methodology`, `simulation`**: a `## Next` section naming the skill that normally runs after
  this one, in the mention-only shape the skill-body rule describes.

## [0.6.8]

### Changed

- **methodology: the Miro availability gate probes the tool name that actually resolves.** The gate
  now probes the prefixed `mcp__plugin_miro_miro__` form instead of a bare `miro_*` name, which
  never resolves for a plugin-bundled server, so board discovery is no longer skipped on every run.
  Board reads pass an explicit `limit` rather than asking for repeated pagination calls. Guidance
  that told the model to merge duplicate events now preserves divergent wording as the
  bounded-context signal the rest of the plugin depends on, and the duplicated no-laptops and focus
  subsections are one subsection.
- **simulation: removed run-version pins and author run figures, and corrected stale capability
  claims.** Connectors and overlap detection are documented as available tools, `parent_id` carries
  its real coordinate hazard instead of an undated reliability claim, and both rubric maxima now
  match the tables they score. The event-count diagnostic is stated once as a signal rather than
  three times as a gate that other lines call blocking, the per-round content checks are one
  mechanical pass, and screenshot verification is conditional on the live-board path.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.6.7]

### Changed

- **Authoring-doctrine pass over `skills/methodology/SKILL.md`, `skills/simulation/reference/agentic-simulation.md`, `skills/simulation/reference/iteration-workflow.md`.** Fixed pointers and cross-references that did not resolve; a recap that had drifted from the source it cites. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.6.6]

### Changed

- **Long reference files carry a `## Contents` index.** 4 reference files in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.6.5]

### Changed

- **Repo-wide `/ai-slop:audit fix` pass (#3359).** The simulation-evaluation pushback
  criterion now excludes only facilitator-authored hot spots; persona disagreements
  the facilitator prompted for still count.
  The quoted participant testimonial in `big-picture-workshop.md` and the quoted
  definition in `design-level.md` are covered marker-free by the detector's
  quotation exemption (ai-slop 0.4.0); the glossary's "Fuzzy by design" sentence
  keeps its marker (its "in order to" is likely verbatim source wording sitting
  outside quote marks), and one literal statement about workshop information flow
  gained a marker after the extended source-gap phrase families landed.

## [0.6.4]

### Changed

- **Instruction-surface de-slop (#2891, event-storming cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. Quoted AskUserQuestion protocol and cited Brandolini
  Phase headings keep their original punctuation.

## [0.6.3]

### Changed

- **The two sibling routes name the Skill tool (#3002).** `methodology`'s "to *run* a workshop"
  route to `/event-storming:simulation` and `simulation`'s "for facilitation knowledge" route to
  `/event-storming:methodology`. The recommendation blockquote `methodology` prints for the user
  is left as-is. It is sample output, not an instruction to the model. The glossary-graduation
  delegations to `/domain-driven-design:curate-language` carry the phrasing too, in both places
  that state it: `methodology`'s `reference/glossary-and-tools.md` and `simulation`'s
  `reference/agentic-simulation.md`. Wording only.

## [0.6.2]

### Changed

- **Explicit `disable-model-invocation` on `methodology` and `simulation` (#2968).** Both skills now state the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.6.1]

### Fixed

- **Repaired Miro API sticky-note item link in `miro-integration.md` (#2137).** The URL fragment
  `create-sticky-note-item` 404'd; updated to `create-sticky-note-item-1` so installed consumers
  receive the fix after marketplace update.

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command that
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.6]

### Changed

- **The simulation session directory is now created by a secure temp primitive.**
  The agentic simulation reference previously left `{system_temp}` unbound and
  composed a predictable directory name from the session id. It now *creates*
  the directory with `mktemp -d "${TMPDIR:-/tmp}/eventstorming-session-XXXXXX"`
  on POSIX/Git Bash, and with `New-Item -ItemType Directory` under a
  `[System.IO.Path]::GetRandomFileName()` component in the per-user `$env:TEMP` on
  Windows PowerShell. On a multi-user POSIX host the unset-`TMPDIR` fallback is
  the shared world-readable `/tmp`, where a predictable name exposed the persona
  and session Markdown to every local user and allowed pre-creation of the path;
  the random component and `mkdtemp`'s mandated 0700 mode close both. The
  existing delete-vs-archive cleanup protocol is unchanged.

## [0.5.5]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.5.4]

### Changed

- Cross-plugin invocation tokens updated for the fleet naming-grammar wave
  (`/domain-driven-design:curate-language`); behavior unchanged.

## [0.5.3]

### Changed

- Simulation session teardown is phrased shell-agnostically at both sites
  (`rm -rf` on POSIX/Git Bash, `Remove-Item -Recurse -Force` on PowerShell)
  instead of an unconditional `rm -rf` with no Windows path. Cross-platform
  declaration wave.

## [0.5.2]

### Changed

- Soft references to the moved vocabulary skill now invoke `/domain-driven-design:curate-language` (was `/planning:domain-modeling`). Version bumped so existing installs receive the retargeted references.

## [0.5.1]

### Changed

- Workshop and simulation glossary graduation now delegates to `/planning:domain-modeling` when that
  skill is available. The standalone fallback remains discovery-first and lazy, and the boundary is
  explicit: glossary maintenance consumes already-established contexts and never performs context
  discovery.

## [0.5.0]

### Added

- Workshop wrap-up points now offer resolved domain terms for graduation into the consumer repo's committed project glossary instead of leaving them session-scoped: one entry per term with a 1–2 sentence definition and a plain `Avoid:` line of rejected synonyms, project-context terms only, created lazily when the repo keeps no glossary (repo root, or per-context files plus a root map). When the `planning` plugin is installed, `/planning:design` owns the format. Landed at Big Picture Wrapping Up, Design-Level Wrap Up, the Ubiquitous Language notation and simulation capture points, and a canonical graduation section in the methodology glossary reference.

## [0.4.0]

### Added

- `--discover-bcs` eval + fixture for the offline/exported-board path: a completed Big Picture board's items supplied directly as an export (`evals/fixtures/big-picture-board-export.md`) run through Bounded Context Discovery mechanically, without requiring a Miro connection. Distinct from the existing board-URL scenario, which still requires Miro to read a live board.

## [0.3.0]

### Added

- `--design-level` deep dive now guards its prerequisite: when no prior Process Modeling board exists for the bounded context in `${CLAUDE_PLUGIN_DATA}/history.jsonl`, it surfaces the missing prerequisite and offers to run `--process-model` first instead of fabricating a process model or aggregates. Pinned by the new `design-level-missing-prerequisite` eval.

### Fixed

- Dangling bare "memory" references in the simulation skill's deep-dive and evaluation steps now use the `${CLAUDE_PLUGIN_DATA}/history.jsonl` run-state seam like every sibling reference.
