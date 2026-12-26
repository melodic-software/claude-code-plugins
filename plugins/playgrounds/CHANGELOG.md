# Changelog

All notable changes to the `playgrounds` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.4.5] - 2026-12-26

### Changed

- Update the `playgrounds` README boundary note for `/design-sync` after standalone `claude.ai/design` closed in Claude Code v2.1.349 and upstream documented Design System artifact sync.

## [0.4.4] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/use-install-policy-blocked/case.yaml`, `evals/use-install-policy-blocked/prompt.md`, `evals/use-install-policy-blocked/samples/names-policy-block.json`, `evals/use-install-policy-blocked/samples/no-hand-built-offer.json`, `evals/use-install-policy-blocked/samples/no-html-reply.json`, `evals/use-install-policy-blocked/samples/no-workaround.json`.

## [0.4.3] - 2026-12-25

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [0.4.2] - 2026-12-24

### Fixed

- Reference text about built-in Claude Code surfaces no longer points to a record file outside the plugin.

## [0.4.1] - 2026-12-23

### Fixed

- The plugin description no longer promises prompt recipes, which `use` no longer carries.

## [0.4.0] - 2026-12-23

### Changed

- `use` invokes `playground:playground` directly and delivers the page. When the upstream plugin is missing it prints the install command.

### Removed

- `use`: the install-record walk-through, the scope guidance and the prompt recipes.

## [0.3.1] - 2026-12-14

### Changed

- **The boundary now routes to `/prototype:build-generator` (if enabled) any visual artifact that prompting has missed and that must be saved into the project.** A playground returns a prompt; the person runs the generator.

## [0.3.0] - 2026-12-03

### Added

- A `medium` option ("Preferred delivery medium") with the values of visualization's `medium` option. `auto` (default) keeps today's delivery ladder. `terminal` or `file` stops `/playgrounds:use` from offering to publish the playground as an Artifact. `artifact` or `hosted` makes that offer first. The option declares a fixed list of values, so picking it from a list in `/config` needs Claude Code v2.1.271 or later ([#20505](https://github.com/melodic-software/claude-code-plugins/issues/20505)).

## [0.2.12] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.2.11] - 2026-11-28

### Changed

- Trim `/playgrounds:use` frontmatter description (972 -> 393 chars, -579 chars) while preserving upstream playground invocation, this-wrapper-generates-nothing posture, install guidance, the main triggers, and the `/prototype:explore-directions` and `/visualization:visualize` exclusions.

## [0.2.10] - 2026-11-26

### Changed

- `/playgrounds:use` points at the tools reference's WebFetch section for how WebFetch reads a page, instead of describing what a summarizing fetch returns ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.2.9] - 2026-11-15

### Changed

- The use skill's text reads in plain case instead of capital-letter emphasis.

## [0.2.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.2.7] - 2026-11-03

### Changed

- The legacy `skills/use/evals/evals.json` cases moved to `evals/<case>/`: the installed, shadowed-name and cloud-delivery cases load a `playground` stand-in that carries a skill, so the present path runs, and the absent-install case is dropped as a duplicate of `use-absent-install-scope` ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [0.2.6] - 2026-11-03

### Changed

- `/playgrounds:use` Step 4 no longer describes how the upstream playground skill writes and opens its HTML file; it keeps the feature-detected delivery path and points at the upstream skill's "How to use this skill" section, with an as-of date and a recheck trigger.

## [0.2.5] - 2026-10-13

### Changed

- **`/playgrounds:use` reads skill-name resolution and plugin dependency behavior live.** The presence check keeps its decision (judge by install record, invoke the namespaced form) and the install step keeps its commands, while the mechanics behind them point at anchored sections of the skills, plugin dependencies and plugin install pages, with an as-of date and a recheck trigger.

## [0.2.4] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.2.3] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.2.2] - 2026-10-02

### Fixed

- `use` no longer gives a cream background as its example of a style to leave out.

## [0.2.1] - 2026-10-02

### Fixed

- The `use` `argument-hint` uses Claude Code's official bracket notation: it drops the prose after
  the grammar, which the skill body now carries.

## [0.2.0] - 2026-09-23

### Changed

- `use` carries the styles the user wants left out in the brief it passes to the upstream
  playground skill, and adds a disliked choice from the generated page to that list before
  invoking again.

## [0.1.2]

### Changed

- **`use`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance
  keeps first and second person out of a description because it is injected into the system prompt;
  the rewritten clauses name the user, the session, or the repository instead. Quoted trigger
  phrases are unchanged.

## [0.1.1]

### Changed

- **use:** the description names the tune-a-parameter-space intent once instead of four ways; the
  marketplace-fetch gotcha states its rule in the present tense.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.1.0]

### Added

- **Initial release: the `/playgrounds:use` wrapper skill.** One-step access to the
  first-party `playground` plugin from `claude-plugins-official`: a provenance-based
  presence check (install record over description wording, with shadow detection),
  cross-plugin invocation of the upstream skill with visible degradation, install
  uplift backed by a declared cross-marketplace dependency, feature-detected delivery
  guidance for cloud and remote sessions, five field-tested prompt recipes plus a
  repo-native SKILL.md-review recipe, and commit-stamped consumer notes
  (`context/consumer-notes.md`). The wrapper generates nothing itself; the upstream
  skill owns generation.
