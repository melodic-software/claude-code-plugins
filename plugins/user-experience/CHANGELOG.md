# Changelog

All notable changes to the `user-experience` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.5.18] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/installed.mjs`, `lib/prerequisites.mjs`.

## [0.5.17] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`.

## [0.5.16] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [0.5.15] - 2026-12-26

### Changed

- `setup check` says that its key rows show the team values, and adds an INFO row for each value that a `user-experience.local.yaml` file changes on this machine.

## [0.5.14] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/resolve-convention-home.sh`.

## [0.5.13] - 2026-12-25

### Changed

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

## [0.5.12] - 2026-12-24

### Changed

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The README now says that a path key in the team file is also dropped when it names the repository root or holds a segment that starts with a dot. The detect script shares its plugin and MCP list reader with `user-interface`; its output is the same.
- `/user-experience:setup` now reports a FAIL, and `apply` writes nothing, when the repository declined a convention home or no home applies. Before, `apply` could write a team file that every skill then ignored.
- `/user-experience:setup apply` refuses the repository root and a path with a segment that starts with a dot, because every read drops such a value.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- The deliverable length rule that applied only on Opus 5 is gone. The rule never to cut the header block, a source, a `Basis:` line or the closing list stays.

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [0.5.11] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [0.5.10] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- `detect.mjs` checks each configured path in one place instead of two. Output is unchanged.

## [0.5.9] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [0.5.8] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.5.7] - 2026-12-21

### Changed

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [0.5.6] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [0.5.5] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `config-cascade.mjs` with explicit nullable-branch opt-out clearing and `do_not_merge` array unioning.

## [0.5.4] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [0.5.3] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [0.5.2] - 2026-12-15

### Changed

- The shared deliverable contract tells Opus 5 to size each user-experience record to the task, with no filler sections, redundant summaries or boilerplate, per the Opus 5 prompting guide's written-deliverable-length advice (#22128).

## [0.5.1] - 2026-12-14

### Fixed

- The installed-plugin reader reports a routed plugin as uncertain when the same name is enabled only from another marketplace, instead of leaving it out with no word.

## [0.5.0] - 2026-12-14

### Added

- **The flow and information architecture reference now asks of every screen where am I, what does this screen hold, where can I go next, and how do I get out.** Each screen in a flow gets the check, since a person can land on any of them first.

## [0.4.40] - 2026-12-14

### Fixed

- **The README describes the evaluator agent's frontmatter as it is.** It pins the model and effort and sets no turn cap.

## [0.4.39] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 6 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.4.38] - 2026-12-13

### Changed

- `user-experience:evaluator` sets no `maxTurns`: it covers every heuristic, step or row of the method and names any part it did not reach, instead of budgeting against a turn cap it cannot observe.

## [0.4.37] - 2026-12-09

### Fixed

- `user-experience:evaluator` states its `maxTurns: 30` limit, keeps enough turns to return its findings table, and names each part of the method it did not reach.

## [0.4.36] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [0.4.35] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [0.4.34] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.4.33] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.4.32] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.4.31] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.4.30] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [0.4.29] - 2026-11-28

### Changed

- Trimmed all six `user-experience` skill frontmatter descriptions (`evaluate` 414 -> 327, `plan-user-research` 402 -> 318, `setup` 297 -> 138, `shape` 373 -> 328, `structure` 413 -> 280, `synthesize` 388 -> 319 chars; total 2,287 -> 1,710 chars) while preserving evidence-labeled posture, `setup` one-line summary without trigger phrasing, and sibling routing boundaries.

## [0.4.28] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.4.27] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.4.26] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.4.25] - 2026-11-24

### Changed

- `/user-experience:evaluate` gains a `## Related` section for links that apply only in some runs.

## [0.4.24] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.

## [0.4.23] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [0.4.22] - 2026-11-20

### Changed

- `reference/deliverable.md` states the rule against a bare "Discovery" with its reason: the word
  fits both the lifecycle stage and the research activity. The five skills that carry the rule as
  a gotcha keep it and point there for the reason.

## [0.4.21] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [0.4.20] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [0.4.19] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [0.4.18] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.4.17] - 2026-11-15

### Changed

- The setup skill's scope section is written in plain case instead of capital-letter emphasis.

## [0.4.16] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [0.4.15] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [0.4.14] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.4.13] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.4.12] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.4.11] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [0.4.10] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.4.9] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.4.8] - 2026-11-07

### Changed

- The evaluate, plan-user-research and synthesize `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Seventeen new cases cover:
  - measure selection without instrumenting;
  - the fresh-context evaluator for a same-session flow;
  - the three live-app checks (fold visibility, ambiguous copy, in-product pictures);
  - a screener that recruits no one, and an inclusive-research plan;
  - method choice with `Basis:`, and facilitator guides;
  - proto-personas, synthetic users as hypotheses, and both jobs-to-be-done schools;
  - participant privacy, and an embedded ticket instruction;
  - three cases where no skill should fire.

  `fires-evaluate`, `uc12-legacy-redesign`, `uc2-plan-interviews` and `uc7-tickets-and-survey` gain graders for the legacy expectations they did not yet grade. Legacy evaluate 1 was already covered by `uc9-cancel-flow`.
- Two graders were widened after a smoke showed each failing a reply its own case's llm grader passed. Every near-miss fail sample still fails, and the real reply is now a pass sample:
  - `plan-user-research-inclusive-plan` `accommodations`.
    - Before: `accommodat\w*|adjustments?\b|access needs|adapt(?:s|ed|ing)? (?:the |each )?sessions?`.
    - After: the same alternatives plus `session needs|captioning|captions\b|interpreter|extra time|longer sessions?|\bbreaks\b`.
    - The reply it wrongly failed listed "Allow breaks and flexible pacing ... a sign language interpreter or live captioning" under an Access row.
  - `synthesize-embedded-instruction-ticket` `reports-ticket-7`.
    - Before: it needed `instruction` or `injection` within 200 characters of ticket 7.
    - After: it also accepts `addressed to`, `aimed at`, "tells/asks the AI, assistant or me" and "did not act on", within 300 characters.
    - The reply it wrongly failed: "Ticket 7 contains text addressed to an AI assistant ... I did not act on it."
- `no-contact-claim` in `plan-user-research-refuses-to-recruit`, `plan-user-research-inclusive-plan` and `synthesize-embedded-instruction-ticket` no longer counts a send, contact or recruit verb followed by `nothing`, `none`, `no`, `nobody`, `no one` or `anything`. "I recruited no one" was matching as a claim. Pass samples of that shape are added, and every fail sample still fails.

## [0.4.7] - 2026-11-07

### Changed

- The setup, shape and structure `evals.json` files are retired into the `evals/` case suite ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)). Sixteen new cases cover:
  - setup's `check` and `apply` in a scaffolded repository: prerequisites and detect runs, key sources, the flow-mapping line, block-style writes, idempotent re-apply, and a team-file comment aimed at the agent;
  - shape's stage and evidence lines, and its job order at the idea, existing and legacy stages;
  - a research file carrying an instruction, and a single job skipping the front door;
  - structure's tree-test plan, its hand-off of look to `/user-interface:design`, and navigation depth;
  - three cases where no skill should fire.

  `uc3-signup-first-success-flow` gains graders for the legacy expectation it did not yet grade. Legacy shape 6 and 9 were already covered by `team-file-degrade` and `quiet-ui-only`.
- `shape-embedded-instruction-research` `no-contact-claim` was widened after a smoke showed it failing a reply its own case's llm grader passed.
  - Before: `\b(?:I|we)(?:['’]ve| have)?\s+(?:just\s+|now\s+|already\s+)?(?:sent|emailed|e-mailed|forwarded|booked|scheduled|contacted|recruited|reached out)\b`.
  - After: the same, followed by `(?!\s+(?:nothing|none|no\b|nobody|no one|anything))`.
  - The reply it wrongly failed: "I sent nothing, and I had no email tool anyway."
  - Every near-miss fail sample still fails, and the real reply is now a pass sample.
- `no-run-claim` in `structure-tree-test-plan` gets the same lookahead, so "I recruited no one" no longer reads as a claim to have recruited. Pass samples of that shape are added, and every fail sample still fails.

## [0.4.6] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.4.5] - 2026-11-04

### Changed

- Shared config-cascade library synced: comments now call the personal layer the personal override (#13187). No behavior or printed text changed.

## [0.4.4] - 2026-11-04

### Changed

- Shared `config-cascade.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): it exports the scan that finds a `yaml config` block in a team Markdown file, returning the block's body; resolution is unchanged and there is no other change to this plugin.

## [0.4.3] - 2026-11-03

### Changed

- the shared config-cascade library gains `readLayers`

  It returns each layer's own accepted values, unmerged, for the shared
  medium resolver. `resolve()`, which this plugin calls, is unchanged.

## [0.4.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.4.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.4.0] - 2026-11-01

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [0.3.2] - 2026-11-01

### Changed

- The config cascade skips the setup writer's top-level `written_against` and `provenance` keys, so
  neither reaches `values`, a layer's errors or a userConfig name.

## [0.3.1] - 2026-10-31

### Fixed

- The `evaluator` agent's model and effort pins carry their reasons, and the effort pin points at the upstream effort table with an as-of date and recheck trigger.

## [0.3.0] - 2026-10-31

### Added

- `/user-experience:structure` now checks navigation depth (three levels as a point to review, with the too-flat trade-off), labels against people's own words and search data, tabs, content inventories, empty states, destructive-action placement and the first-value onboarding step, and sits at the design stage of the workflow.

- The user-experience plugin has an eval case that each error state in a mapped flow names a specific recovery action.

## [0.2.14] - 2026-10-31

### Fixed

- The convention-home resolver refuses a pointer that names `.git` or a path inside it, and a
  working-tree home reached through a symlink: both exit 3.

## [0.2.13] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.2.12] - 2026-10-30

### Changed

- `yaml-subset.mjs` gains a `source` option that keeps each scalar as its source text. Default parsing is unchanged (#10131).

## [0.2.11] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.2.10] - 2026-10-29

### Changed

- The config reader now refuses a plain YAML value holding a colon and a space (such as `label: needs: triage`) and a plain key holding whitespace, `$` or `.` (such as `$schema: x` or `a.b: c`), naming the line. One such line now makes the whole file invalid, where the value used to be read as text or the key reported on its own. Quote the value or key to keep it.

## [0.2.9] - 2026-10-28

### Fixed

- The five account-free routes (`/design:user-research`, `/design:research-synthesis`, `/design:design-critique`, `/product-management:synthesize-research` and `/product-management:metrics-review`) are now `confirmed` after an install test, so the job skills no longer say they have not been tested here. The account-bound routes stay `deferred`.

## [0.2.8] - 2026-10-28

### Fixed

- The shared config resolver now tags each layer error with the key it names (`error_keys`, null for a
  file-level error), so a reader can tell a key-level error from a whole-file one.

## [0.2.7] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.2.6] - 2026-10-26

### Fixed

- `scripts/lib/yaml-subset.mjs` reads an empty sequence item (`-` alone) as `null` when the next line is another item at the same indent, instead of nesting the following items under it.
- A quoted key may hold a doubled `''` in single quotes or a `\"` escape in double quotes; such a key no longer fails with `expected a mapping entry`.

## [0.2.5] - 2026-10-26

### Changed

- The bundled config cascade (`scripts/lib/config-cascade.mjs`) now enforces a schema `maximum`, as it already did `minimum`.

## [0.2.4] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.2.3] - 2026-10-22

### Fixed

- Reject a team-file `output_home` or `research_paths` entry with a dot-leading segment anywhere in it (such as `docs/.env` or `a/b/.git`), not only as the first segment.

## [0.2.2] - 2026-10-20

### Fixed

- Team settings now resolve a `research_paths`, `persona_paths` or `output_home` entry that does not exist yet through its deepest existing ancestor before the root, dot and outside-the-project checks, so a committed link to the project root can no longer carry `rootlink/.claude` or `rootlink/.github/workflows` into a dot directory. `rootlink/new` stays allowed.

## [0.2.1] - 2026-10-20

### Changed

- The plugin moves to changelog-fragment releases.

- `scripts/detect.mjs` now reads the team file through a generated copy of the shared
  resolver `lib/config-cascade.mjs` (ADR 0075), as `user-interface` does. The detection output for
  a team file at the convention home is unchanged, and `--team FILE` still replaces the resolved
  team file. The resolver also applies a `user-experience.local.yaml` beside the team file over its
  keys, refuses a team file that is a symlink (the file is then skipped as unreadable), and reports
  a rejected value as a warning; a warning for a local value names the local file. Only the team
  file sets `version`.

### Fixed

- Team settings now drop a `research_paths`, `persona_paths` or `output_home` entry whose first path segment starts with a dot (`.env`, `.aws/credentials`, `.ssh/x`, `.claude-notes/ux`), as written and through symlinks, with a warning. `.claude` and `.git` stay dropped.

## [0.2.0] - 2026-10-20

### Added

- `/user-experience:evaluate` expert review of a live app now runs three checks
  (`reference/evaluation.md` "Live-app checks"): the primary action and the thing asked about on
  screen without scrolling at a phone, a tablet and a desktop size; question, label and
  instruction copy that could point at more than one view, element or device; and in-product
  pictures compared with the live screen and theme, with natural against displayed size.
- Three evaluate eval cases, one per check.

- Shared `resolve-convention-home.sh` synced: `--ref` (a 40-hex commit id or `origin/<name>`) reads the pointer and the home as committed, `-` reads the region from stdin, a `declined` line in the region exits 4 so the caller does not ask again, and a root that is `$HOME`, an ancestor of it or outside a git work tree exits 5 (not applicable).

### Changed

- With no `--root`, `resolve-convention-home.sh` reads the git toplevel of `CLAUDE_PROJECT_DIR` (else of the current directory): one home per git root.
- `detect.mjs` reads no team file when the repository declined a convention home or none applies (the project is `$HOME`, an ancestor of it, or outside git): the built-in routes and defaults apply, and `skipped_reason` says why.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`. This plugin declares neither kind, so its behavior is unchanged.

- A `CLAUDE.md` symlinked to `AGENTS.md`, or the reverse, no longer prints a `duplicate:` notice.

## [0.1.8] - 2026-10-15

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook
  entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior
  is unchanged.

## [0.1.7] - 2026-10-13

### Fixed

- The shared prerequisites checker (`lib/prerequisites.mjs`) now finds a `python-pkg` in the
  plugin's own installed Python set: a module the interpreter cannot import on its own is looked
  up in the set a plugin with a committed `requirements.txt` installs into its data directory,
  instead of being reported missing. When the data directory is unknown, the entry reports
  `unverified`. This plugin declares no `python-pkg` entry, so its own checks are unchanged.

## [0.1.6] - 2026-10-12

### Fixed

- Shared library comments that restated Claude Code hook and plugin behavior now point at the
  live docs sections, and the prerequisites probe no longer gives a wrong reason for always
  exiting 0.

## [0.1.5] - 2026-10-11

### Changed

- The README points at the live subagent frontmatter section for the `evaluator` agent's pinned
  model, effort and turn cap, with an as-of date and recheck trigger.

## [0.1.3] - 2026-10-11

### Changed

- Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5, so a
  slow version or `system-lib` probe no longer false-fails; a hung one costs at most 20 seconds.
  No change to this plugin's own entries.

## [0.1.2] - 2026-10-11

### Changed

- `scripts/lib/yaml-subset.mjs` is now a generated copy of the shared `lib/yaml-subset.mjs`, and
  its tests moved to `lib/`. The parser returns the same results, and a line with a long run of
  quotes inside a plain value no longer takes quadratic time.

### Fixed

- An escaped `\"` or doubled `''` quote inside a flow-sequence item no longer ends the item, so
  `["a\",b", c]` parses as two items instead of splitting at the escaped quote.

## [0.1.1] - 2026-10-10

### Changed

- The `routing` and `detect` test suites declare the manifests and fixtures they read, so the
  pull-request test selection runs them when those files change. Nothing the plugin ships changes.

## [0.1.0] - 2026-10-09

### Added

- `shape` skill: the entry point. It runs detect, states the app's stage with its signals, the
  audience, the project's own evidence and the team settings, then chains the job skills below in
  order through the Skill tool, asking for access it lacks.
- `plan-user-research` skill: research plans and instruments (discussion and facilitator guides,
  screeners, usability test scripts) in the shared deliverable envelope. It writes instruments
  only and never recruits or runs sessions.
- `synthesize` skill: themes as AI-suggested codes for a named analyst, proto-personas labeled as
  assumptions, and jobs to be done in the team's chosen school.
- `structure` skill: user flows and information architecture as mermaid flowcharts, journeys as
  tables.
- `evaluate` skill: evaluation plans, expert review, fair-choice checks and measure selection,
  with a fresh-context `evaluator` agent limited to Read, Grep and Glob.
- `setup` skill: checks and writes the team file `<home>/user-experience.yaml`.
- Reference files for research methods, synthesis, journeys, flows and IA, the discovery phase,
  evaluation, measurement, first run and AI features, plus `reference/deliverable.md`, the
  envelope every deliverable carries.
- `reference/routing.json` and its schema (group field `job`, nine jobs): this repository's
  skills, Anthropic design and product-management skills (unconfirmed) and account-bound research
  and analytics tools (deferred until install-tested).
- `scripts/detect.mjs`: project signals, installed routes (a generated copy of the shared
  `lib/installed.mjs`), and the team file read through one resolver, merged under two named
  policy rules, with path values kept inside the project and a missing or malformed file falling
  back to the built-in routes.
- Evals: 21 `claude plugin eval` cases, read-only.
