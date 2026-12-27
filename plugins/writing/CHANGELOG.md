# Changelog

All notable changes to the `writing` plugin are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.7.5] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.7.4] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/read-verification.sh`.

## [0.7.3] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.7.2] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [0.7.1] - 2026-12-24

### Changed

- `/writing:be-concise` now breaks a dense text up without shortening it when you ask it to: it lists every decision, takes them one at a time and drops nothing. It says in one line that `/adhd:clarify` is the skill made for this. Before, its instructions said not to do it.

- The `/writing:be-concise` sources page no longer names a deleted convention.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `/writing:be-concise` now says at the start of its instructions what a reply about a short text holds: the rewrite, the original and both word counts. It leaves the original out when you ask for the rewrite only.
- It keeps one hedge per claim where the doubt is real, and cuts the rest.
- Its description now names a rambling draft and a short comment as reasons to load it.

## [0.7.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`. They also say that the default is `on` before Claude Code 2.1.334.

- **`be-concise`**: the skill now tells Claude, at the point where it reads the target, not to rewrite text that an agent follows, such as a skill body or a rules file, and to name `/docs-hygiene:write-for-agents` instead. The rule stood only at the end of the skill, and runs noted it and rewrote the text anyway. Documents written for people, such as a README, a runbook or `CONTRIBUTING.md`, are still reshaped, even if agents read them too.

- `be-concise`: the Boundary section says that a document written for people stays in scope even if agents read it too.

## [0.6.1] - 2026-12-23

### Changed

- `/writing:be-concise` no longer sends repository markdown to `/docs-hygiene:compress`, whose shortening action is retired.

## [0.6.0] - 2026-12-14

### Changed

- `/writing:be-concise` doctrine adds an announcement rule to property 1: text for readers outside the team opens with what the reader gets, tested by "why would a stranger care?", and author-only figures move lower rather than out. Its sources gain records for Nielsen Norman Group microcontent and the GitHub Docs release-notes guidance.

## [0.5.4] - 2026-12-14

### Changed

- **`be-concise`: `native_suggestions` resolves through a numbered list of layers**, stopping at the first one set; an invalid value at that layer is named and resolves `on`.

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.5.3] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [0.5.2] - 2026-12-09

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

## [0.5.1] - 2026-12-03

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [0.5.0] - 2026-12-02

### Added

- A bare `/writing:be-concise` now ends by suggesting `/output-style` for a standing terse baseline, leaving the style to the person; the skill never runs the command itself. A run called with `--unattended` writes `Withheld suggestion (unattended): /output-style` instead.
- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and a `writing.yaml` key, turns that suggestion off. The option's `/config` picker needs Claude Code v2.1.271 or later.

## [0.4.11] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.4.10] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.4.9] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.4.8] - 2026-11-28

### Changed

- Trimmed `be-concise` skill frontmatter description (990 -> 419 chars, saving 571 chars) while preserving standing posture and target word-count modes, safety guarantees, triggers, and all four cross-plugin `Not for` exclusions.

## [0.4.7] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [0.4.6] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.4.5] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.4.4] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.4.3] - 2026-11-18

### Changed

- `be-concise` sources no longer restate their upstream pages: the Inverted Pyramid, F-shaped
  pattern, Google style guide, ACUS, DOE and kernel entries now say how the doctrine uses each
  source and point to it live, the licensing entry states our quoting rule, and the doctrine's
  Concise output style line says this skill's floor governs where the two differ.

## [0.4.2] - 2026-11-15

### Changed

- The be-concise doctrine points at the `ai-slop` catalog entries for the bold-text boundaries instead of quoting them.

## [0.4.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.4.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.3.4] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.3.3] - 2026-11-11

### Changed

- `be-concise`'s doctrine cites the reading-share and usability figures through their records in `sources.md` instead of repeating the percentages. No behavior change.

## [0.3.2] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.3.1] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.3.0] - 2026-11-06

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `<home>/writing.yaml`, read from the default branch by `lib/read-verification.sh` and validated by the new `schemas/writing.schema.json`. `/writing:be-concise` follows it for its fresh-context semantic diff: `strict` runs the diff on every rewrite whatever its size, and `light` and `off` run none, record `verification: skipped (<level>)` and say the meaning was not independently checked.

## [0.2.2] - 2026-11-03

### Fixed

- `be-concise` declines again to restructure a dense message without shortening it and to reshape agent-facing instruction prose, even when the plugin it routes to is not enabled ([#12846](https://github.com/melodic-software/claude-code-plugins/issues/12846)).
- `be-concise` runs its semantic-diff check when the original has more than three paragraphs or more than 250 words. It used to say "longer than a few paragraphs", which a model could not check.
- Routes to `docs-hygiene` skills say "enabled" where they said "installed".
- The wall-of-text eval fixture uses a relative deadline in place of a date that has passed.

## [0.2.1] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).
- Its fixtures moved to `evals/fixtures/`, copied into the workspace by each case's scaffold.

## [0.2.0] - 2026-10-20

### Added

- Three outcome eval cases under `evals/` and a frozen trigger-probe set under `probes/`.

### Changed

- Shorter body for `be-concise`. Eval cases measured it against the old text before it shipped. Its description keeps the original text, because the shorter description triggered on fewer held-out requests.

## [0.1.6] - 2026-10-13

### Changed

- be-concise: stop restating which content the Claude Code Concise output style keeps; point at its live section from one record.

## [0.1.5] - 2026-10-03

### Changed

- Cross-plugin routing to plugins that now install disabled says "enabled" where it said "installed": an installed but disabled plugin exposes no skills ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.1.4] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.1.3] - 2026-10-02

### Fixed

- The `be-concise` `argument-hint` uses Claude Code's official bracket notation: it drops the prose
  after the grammar, which the skill body now carries.

## [0.1.2] - 2026-09-28

### Changed

- The `be-concise` reference spoke `sources.md` opens with a Contents block of section anchors,
  so skill-quality check 26 (long spoke files carry a table of contents) passes on it.

## [0.1.1] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.1.0] - 2026-09-05

### Added

- Initial release: the `be-concise` skill, which reshapes prose so a scanning
  reader gets the point. Bottom line first, no more words than the meaning
  needs, structure that survives scanning, factual tone.
- Two modes: bare invocation sets a standing posture for the session; a target
  gets reshaped, with before and after word counts reported.
- A completeness floor that never drops a decision, number, ask, error or
  warning, never breaks a destination's structural contract, and never edits an
  already-posted record in place without being told to.
- `reference/doctrine.md` and `reference/sources.md`, paraphrasing Nielsen
  Norman Group, GOV.UK, the US federal plain-language guidelines, Google,
  Microsoft and BLUF with drift stamps. No upstream article text is vendored.
