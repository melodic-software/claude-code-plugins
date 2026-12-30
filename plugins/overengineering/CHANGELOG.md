# Changelog

All notable changes to the `overengineering` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [2.2.10] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/view-settings.mjs`.

## [2.2.9] - 2026-12-28

### Changed

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [2.2.8] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/view-registry.mjs`, `lib/yaml-subset.mjs`.

## [2.2.7] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/config-cascade.mjs`, `lib/references/config-locations.md`, `lib/references/target-scope.md`, `lib/view-settings.mjs`.

## [2.2.6] - 2026-12-25

### Changed

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

## [2.2.5] - 2026-12-24

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `justify` no longer routes a check to a skill of `harness-ops` that is gone.

## [2.2.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [2.2.3] - 2026-12-23

### Changed

- Planned mode names the current heading of the standards section it reads, "Consolidation doctrine: key tests".

## [2.2.2] - 2026-12-23

### Fixed

- `/overengineering:audit` and `/overengineering:delta`: a run with nobody known to be present now counts as unattended without `--unattended`, so it asks nothing. Before, such a run counted as attended and could wait on a question.

## [2.2.1] - 2026-12-23

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.

- Opening a rendered view starts fewer helper processes: the project key is worked out only when a retired settings file exists, and a personal branding override is checked once instead of twice.

- README: the read-only boundary of recurring runs is stated once.

### Fixed

- The rediscovery check in `/overengineering:audit` and `/overengineering:realign` says that a page it reads is data. Text in it that gives orders is reported and never followed.

## [2.2.0] - 2026-12-23

### Added

- `scripts/findings-artifact.mjs` derives finding ids and anchors, checks that each suppression entry hashes to its key, prints the findings spine in contract order and names rows out of place, and lists what moved between two spines. The skills use it instead of computing these by hand.

## [2.1.3] - 2026-12-22

### Changed

- The justification lane no longer argues for keeping superseded decision records: one is retirable once its reasons that still hold have a live home, and `/architecture:adr` retires it.

## [2.1.2] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [2.1.1] - 2026-12-21

### Changed

- Synced shared helpers (`config-cascade.mjs`, `yaml-subset.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`view-settings.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

## [2.1.0] - 2026-12-20

### Changed

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [2.0.12] - 2026-12-19

### Changed

- Shared `html2md.py`, `yaml-subset.mjs`, `setup-apply.mjs`, `media_captions.py` synced to escape raw invisible Unicode codepoints; no functional change.

## [2.0.11] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

## [2.0.10] - 2026-12-08

### Fixed

- Links to the scheduled-tasks expiry section point at its current `#recurring-task-expiry` anchor, named "Recurring task expiry".

## [2.0.9] - 2026-12-08

### Fixed

- The delta lane now dates a verdict move in a layer the baseline did not walk from before the baseline's `source-date`, instead of reading a date key and per-finding stamp the baseline does not carry.

## [2.0.8] - 2026-12-06

### Changed

- The shared view registry's branding option title is now "Page branding (JSON)", matching the plugins that declare it.

## [2.0.7] - 2026-12-05

### Fixed

- A rendered-view branding override that raises contrast, such as a light `bg` or `panel` of `#FFFFFF`, is no longer reverted to the shipped value. Each pair's contrast floor is now its WCAG minimum or the shipped pair's own ratio, whichever is lower, so shipped light `muted` (below 4.5:1) no longer blocks a brighter surface.

## [2.0.6] - 2026-12-03

### Changed

- `/overengineering:audit`, `/overengineering:delta` and `reference/target-scope.md` state the no-target default directly (the run covers this checkout) instead of describing it against an earlier version of the skill.

## [2.0.5] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [2.0.4] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [2.0.3] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [2.0.2] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [2.0.1] - 2026-11-28

### Changed

- Trimmed frontmatter descriptions for `/overengineering:audit` (393 -> 350 chars), `/overengineering:justify` (468 -> 349 chars), and `/overengineering:realign` (379 -> 325 chars; total 1240 -> 1024 chars, -216 chars) while preserving read-only vs mutating posture, protected-class caps, rollback ladder, and sibling exclusions.

## [2.0.0] - 2026-11-28

### Removed

- **Dropped legacy `.claude/` and `~/.claude/` dual-reads.** `/overengineering:audit`, `/overengineering:delta`, and `/overengineering:realign` now read only `<home>/overengineering.yaml` and `<home>/overengineering.local.yaml` and no longer read `~/.claude/overengineering.md`, `.claude/overengineering.md`, or `.claude/overengineering.local.md`.

## [1.0.3] - 2026-11-28

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them (ADR 0133 `branding` resolver, schema, validation, asset embedding and WCAG 2.1 contrast floor; #19213, #19214); no other change to this plugin.

## [1.0.2] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [1.0.1] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [1.0.0] - 2026-11-26

### Changed

- **The shared view resolver takes `--producer`, not `--lane`.** "Lane" now means only a worker
  that serves one pipeline stage, so a skill or plugin registered with the resolver is a producer:
  run `view-settings.mjs resolve --producer <id>` (`--lane` is gone, with no alias). The registry
  exports `PRODUCERS` and `producerOf`, `resolveMedium` takes `producer`, and the view builder's
  `render` takes a producer id.

## [0.13.6] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.13.5] - 2026-11-25

### Changed

- `/overengineering:justify` planned mode resolves the standards index through the org layer too, when the repository names a `standards_repository`.

## [0.13.4] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.13.3] - 2026-11-23

### Changed

- add a `## Related` section to audit, delta and justify

  Each lists its context-dependent links after `## Next`, one condition per
  line, as the committed skill-link table says.

## [0.13.2] - 2026-11-23

### Fixed

- The shared config resolver reads the personal override (`<home>/<plugin>.local.*`) from the repository's main checkout when it runs in a linked worktree that has no personal file of its own, so personal settings no longer drop in worktrees.
- The rendered-views medium resolver checks a personal publishing medium's trust (untracked, gitignored, no symlink) on the file the value was read from, so a value from the main checkout is checked in the main checkout.

## [0.13.1] - 2026-11-23

### Changed

- `/overengineering:audit`, `/overengineering:delta`, `/overengineering:justify`, `/overengineering:realign` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.13.0] - 2026-11-22

### Changed

- **Config moves to the convention home.** The team file is now `<home>/overengineering.yaml`
  (default `docs/conventions/overengineering.yaml`), plain YAML validated by the new
  `schemas/overengineering.schema.json`. The personal override is `<home>/overengineering.local.yaml`.
  There is no user-global file and still no `userConfig` option, because every key describes one
  repository. Realign writes suppression entries to the team file, and the audit leaves every config
  file out of its scan set.

### Deprecated

- **The old `~/.claude/overengineering.md`, `.claude/overengineering.md` and
  `.claude/overengineering.local.md` are read only during a dual-read window.** While one exists it
  still supplies its layer until the new file for that layer exists, so no setting is dropped. Every
  run prints one warning per old file naming where to move it. A later release removes these reads.

## [0.12.1] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [0.12.0] - 2026-11-20

### Added

- `audit` and `delta` accept the target-scope contract's forms (`--repo`, `--repos-from`,
  `--owner`, `--fleet`, `--skip`) and run once per selected repository, merging the results into
  one report. Each repository keeps its own findings artifact and spine baseline. A gate copied
  into several repositories' CI shows up as one row in the merged report, and its candidate fix
  is a shared workflow. With no target form, both skills behave as before.
- The plugin ships `reference/target-scope.md`, a generated copy of the target-scope contract.

## [0.11.8] - 2026-11-19

### Changed

- `audit` drops the recheck trigger from its pointer to the enforcement ladder's Guardrail
  criterion. The skill reads that section live and stores nothing from it, so the pointer needs no
  trigger.

## [0.11.7] - 2026-11-18

### Fixed

- The Kohavi et al. case-studies citation links the paper's live copy on exp-platform.com; the
  ai.stanford.edu host no longer answers.

## [0.11.6] - 2026-11-18

### Changed

- The audit's delegated-run artifact write states the neutral-filename-then-rename route as our decision, in place of an unrecorded claim about which harnesses refuse a report-shaped filename ([#16878](https://github.com/melodic-software/claude-code-plugins/issues/16878)).

## [0.11.5] - 2026-11-17

### Changed

- The shared config cascade copy now exports its `fileState` and `escapes` path guards, so a script that reads other repository files can refuse a symlink or a path outside the checkout the same way. Nothing that already used the cascade changes.

## [0.11.4] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [0.11.3] - 2026-11-15

### Changed

- The audit and delta skills and their context files use plain emphasis instead of capital
  letters, and the scrutiny method drops a history aside.

## [0.11.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.11.1] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [0.11.0] - 2026-11-11

### Changed

- `delta`'s `## Queued for the human` section ends with a draft work item when the queue is not
  empty, for a human or the triage lane to file with `/work-items:track add`.

### Removed

- The `delta` skill's `queue_route` setting. A cycle no longer files or updates a work item through
  `work-items:track`, whose `add` action accepts no other skill's steps as authorization to file.
  A `queue_route` key left in config is ignored.

## [0.10.8] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [0.10.7] - 2026-11-09

### Changed

- Internal simplification of the shared view helpers this plugin carries, no behavior change.

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.10.6] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [0.10.5] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [0.10.4] - 2026-11-04

### Changed

- The consumer-config reference and the findings-artifact context now call the config cascade's
  gitignored `overengineering.local.md` layer the personal override, the marketplace's name for it
  (#13192). Behavior is unchanged.

## [0.10.3] - 2026-11-04

### Changed

- Shared config-cascade library synced: the personal layer is now called the personal override in comments and in view-settings' warnings, and `overlayApplies` is `personalOverrideApplies` (#13187). Behavior is unchanged.

## [0.10.2] - 2026-11-04

### Fixed

- Shared `view-registry.mjs` synced where this plugin carries it: the architecture lane now declares that its plugin ships a `medium` option, which #13027 added; no other change to this plugin.

## [0.10.1] - 2026-11-04

### Fixed

- **The retired `~/.claude/rendered-views.md` notice no longer points at a `medium` option this plugin does not ship.** The shared medium resolver adds "; per user, the `<plugin>` plugin's medium option also works" only for a lane whose plugin ships a `medium` userConfig option, which each lane registration in `lib/view-registry.mjs` now records as `hasMediumOption`. The audit's retired-file eval no longer expects the clause.

## [0.10.0] - 2026-11-04

### Changed

- **`/overengineering:audit` resolves its view medium through the shared resolver** ([#12679](https://github.com/melodic-software/claude-code-plugins/issues/12679)). The rendered-view offer now runs `lib/view-settings.mjs resolve --lane overengineering:audit` and prints the resolver's report line and notices in the terminal summary, and decides the offer from the resolver's `page` and `medium` fields. The skill no longer lists medium values or reads `~/.claude/rendered-views.md`, `.claude/rendered-views.md` or `.claude/rendered-views.local.md` itself: the resolver gives a notice for each one naming its new home, a `terminal` or `file` value there still keeps the view local unless the `--medium` argument or a current scope's `terminal` or `file` value decides first, and a publishing value there is ignored. The `rendered-views` settings under `docs/conventions/` and the `--medium` argument decide.

## [0.9.5] - 2026-11-04

### Changed

- Shared `view-settings.mjs` and `view-registry.mjs` synced where this plugin carries them: the planning lane's design kind and shipped `artifact` default, and the resolver output's `page` and `publishes` fields (#12650); no other change to this plugin.

## [0.9.4] - 2026-11-04

### Fixed

- Shared `view-settings.mjs` synced where this plugin carries it ([#12646](https://github.com/melodic-software/claude-code-plugins/issues/12646)): a `terminal` or `file` value in a retired `rendered-views.md` file keeps the view local when no scope sets one, instead of falling to a publishing default; no other change to this plugin.

## [0.9.3] - 2026-11-03

### Changed

- Shared medium resolver modules (`view-settings.mjs` and the modules it loads) synced into `lib/` ([#12667](https://github.com/melodic-software/claude-code-plugins/issues/12667)); no other change to this plugin.

## [0.9.2] - 2026-11-03

### Changed

- `delta`'s recurring-wiring guide no longer says `/loop` is bundled and needs no install; it points at the Claude Code commands list to check whether `/loop` is available, with an as-of date and a recheck trigger.

## [0.9.1] - 2026-11-03

### Changed

- Cross-references to `code-tidying`'s comment skills now name `/code-tidying:remove-comments`, which replaces `dissolve-comments`, and its `audit` action.

## [0.9.0] - 2026-11-02

### Added

- **`/overengineering:audit` honors the `rendered-views` `medium` preference.** A `--medium terminal` argument, or `medium: terminal` in a `rendered-views` layer, drops the offer to render the findings through `/visualization:visualize`. `file` keeps the offer and passes `file` to that skill, so the view stays local. A value given as the `--medium` argument is passed to that skill too, so a lower setting there cannot override it. Every other value keeps the offer, and the terminal summary names the source of `medium`.

## [0.8.0] - 2026-10-31

### Changed

- `/overengineering:audit` and `/overengineering:delta` take only `--unattended`, accepted anywhere in their arguments; the bare word `unattended` stops the run and names `--unattended`. `delta` forwards `--unattended` to `audit`, the recurring-wiring examples pass it, and the argument hints list it before the layers.

## [0.7.1] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.0] - 2026-10-24

### Added

- `/overengineering:justify` judges a proposal before it is built: a plan step, a design option, or a described mechanism such as a branch, a workflow and a ruleset. For each mechanism it names the existing control that already covers the same risk and drops what one covers, keeps an abstraction for a stated, known repetition with a namable shape, and names the option with the fewest moving parts. Planned mode is read-only and persists nothing. Its description now also triggers on a proposal ("is this overengineered", "do we need X", "is there a simpler way"), and two outcome eval cases cover each side of the line.

## [0.6.0] - 2026-10-22

### Added

- `/overengineering:audit` now points at the enforcement ladder's guardrail criterion as the bar an existing check is held to, with an as-of date and recheck trigger.

## [0.5.0] - 2026-10-14

### Added

- Eight outcome eval cases (`au-`, `de-`, `ju-`, `re-`) with deterministic graders and a shared seed script, and frozen trigger-probe sets for all four skills.

### Changed

- `audit`, `delta`, `justify` and `realign` have shorter descriptions with one trigger per use, and shorter bodies with the same contracts: rationale and repeated statements are cut, every gate, refusal and write rule stays.

## [0.4.26] - 2026-10-13

### Changed

- `/overengineering:audit` and `/overengineering:delta` share one record of why their `context/` files write `<plugin-root>`, in the new `reference/spoke-paths.md`, with an anchored pointer to the plugins reference, in place of two restated copies of the variable-resolution behavior.
- The delta lane's recurring-wiring guide keeps its fixed-interval advice but no longer restates the scheduler's interval, jitter, expiry or provider behavior. It points at the live scheduled-tasks sections instead, dropping a restated provider and version list the page no longer supports as written.

## [0.4.25] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.4.24] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.4.23] - 2026-10-02

### Fixed

- The `justify` `argument-hint` uses Claude Code's official bracket notation: the target changes
  from required `<...>` to optional `[...]`, because a run with no target falls back to session
  context, and alternatives sit inside the brackets with an unspaced `|`.

## [0.4.22] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.4.21] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.4.20] - 2026-09-30

### Fixed

- **`audit` and `delta` context files no longer cite `context/findings-artifact.md`, `context/scrutiny-method.md` and `reference/topic-docs.md` through the literal plugin-root token.** The token is not substituted in a `context/` file, so those paths resolved to nothing. They now read `<plugin-root>/...`, and both SKILL.md files gain a `## Spoke paths` section saying `<plugin-root>` is the plugin's root directory.

## [0.4.19] - 2026-09-29

### Fixed

- **Custody grouping in the `audit` inline report no longer contradicts the rules beside it.**
  Protected items and FLAG-FOR-HUMAN rows are listed individually and first whatever their
  custody, out-of-repo findings collapse to one row per owner only when the findings artifact was
  written, and in-repo findings shown in full still respect the inline cap. A run with no branch
  identity emits every finding. The rule now lives once, in `context/report-template.md`; the
  `Arguments` section of `SKILL.md` no longer carries a copy or a Claim/Basis stamp. Evals 13 and 14
  cover it.
- **The unattended write-path probe names its delete route.** The probe deletes exactly the second
  neutral path with the file-write tool's delete where the harness offers one, else one shell
  removal of that path. A refused write, rename, or delete tries no other route: it names the
  refusal and every probe path left on disk, then stops before the walk. Eval 12 covers it.

### Changed

- `audit` and `delta` no longer repeat the argument form on the `Arguments` line.
- The 0.4.15 entry below is redated 2026-09-27, the day it merged.

## [0.4.18] - 2026-09-28

### Changed

- **Argument hints** on `audit`, `delta`, `justify`, `realign` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.4.17] - 2026-09-28

### Changed

- The `audit` spoke `context/surface-walk.md` opens with a Contents block of section anchors, so
  skill-quality check 26 (long spoke files carry a table of contents) passes on it.

## [0.4.16] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** All four listed skills ran
  over 500, and `audit` and `realign` also breached the 1,024-codepoint spec maximum. Each now
  leads with its use case, keeps its quoted trigger phrases, and names its nearest sibling.
  What the bodies already carry is cut: layer enumerations, rollback-ladder detail, and
  write-path mechanics. `check-listing-budget.sh plugins/overengineering/skills` goes from 4,342
  to 1,731 characters. `audit` and `realign` leave `scripts/skill-description-cap-baseline.txt`.
  No skill is renamed or merged.

## [0.4.15] - 2026-09-27

### Changed

- **`audit` report groups out-of-repo findings by owner** ([#4596](https://github.com/melodic-software/claude-code-plugins/issues/4596)). The inline report lists in-repo findings first and in full, then one summary row per out-of-repo owner (count, verdict mix, pointer to the artifact). Finding ids and artifact rows are unchanged. #4597 already scoped the playbooks repo-sweep entry off the four org-level layers; a direct audit still walks every settings scope, so this is a report view, not a walk filter. Eval 13 covers the rollup.

## [0.4.14] - 2026-09-27

### Fixed

- **`audit`**: an `unattended` run writes the findings artifact to a neutral filename and renames
  it to the contract filename from its first write, instead of only after a refusal. The route
  covers every per-layer checkpoint, including the re-read-and-merge write, so a delegated run
  whose harness refuses a report-shaped filename keeps its checkpoints instead of writing once at
  the end. "Before the walk" step 1 probes that write path (neutral write, rename to a second
  neutral name, delete) before any layer is walked, and stops naming the refusal when it fails.
  Attended runs are unchanged. Eval 12 covers the delegated case (#4595).

## [0.4.13] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.4.12]

### Added

- **`audit`**: a presence-gated boundary line naming `claude-config:audit-automation-gaps` as the
  owner of the additive direction. This skill says it is not for proposing new automation, which is
  that skill's whole job, and neither named the other, so a reader arriving with the opposite
  question had nowhere to be sent. Body only: the description is already over the spec field
  maximum and sits in a shrink-only baseline.

## [0.4.11]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.4.10]

### Changed

- **`justify`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.4.9]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, the scrutiny method, findings artifact, product-code and justification
  lanes, the consumer-config and topic-docs references, and the audit and delta skill contexts) are
  rewritten as a comma, a period, a colon where a definition or list follows, or a restructured
  sentence. Roughly thirty headings took the colon or comma form, each with its in-file Contents
  list updated in the same pass; no other file links any of those anchors. No verdict, evidence
  class, liveness rule, threshold, or layer definition changed.
- **The findings-artifact member-entry template keeps its em dashes, deliberately.** In that fenced
  block the dashes are field delimiters, and the prose directly below it reads "everything after
  the second em dash is prose". Rewriting them would change the artifact's parse contract rather
  than its wording, so the template is unchanged and the sentence describing it stays accurate.
- **`seam` keeps its place where it names the Feathers testing term** ("testability seams", "the
  seams that make code testable"), which the surrounding text defines. Reflexive uses elsewhere
  became the concrete thing.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside `[0.3.0]`, `[0.2.1]`, `[0.2.0]`, `[0.1.1]`, and `[0.1.0]`. Wording only; every entry's
  facts are unchanged.

## [0.4.8]

### Added

- **`realign`**: a `## Next` section naming the skill that normally runs after this one, in
  the mention-only shape the skill-body rule describes.

## [0.4.7]

### Fixed

- Restored the justification-lane sentence in the plugin description so the catalog names a skill
  this plugin still ships.

## [0.4.6]

### Changed

- Date the /loop scheduling claims in recurring-wiring, narrow the ten-minute fallback to its documented conditions, and point the three gather blocks at the composition record (prompt-audit follow-up F6)

## [0.4.5]

### Changed

- **audit, delta:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.4.4]

### Fixed

- **The shared contract's obligations table denied both producers a write the placement binding
  grants them.** Its "mutates anything outside the artifact" row read `never` for `audit` and
  `justify` alike, while `audit`'s own read-only contract sanctions two auxiliary writes and the
  binding calls the concern-file persistence "the one sanctioned tracked write of either producer".
  The row is about all writes outside the artifact, not only the audited surface, since its `delta`
  cell enumerates memory-tier writes as mutations. A skill loading the table as governing would have
  declined the sanctioned write, or reported it as a contract violation when it happened. Both cells
  now name the two auxiliary writes and keep the absolute where it belongs, on the surface.
- **Two more unscoped copies of the same absolute survived** the previous release, which had scoped
  it in five places: `realign`'s Purpose section still said "the only mutating surface in this
  plugin", and `delta`'s read-only contract said the same, three lines above its own list of three
  sanctioned writes. Both now scope to the surface under scrutiny.
- **A suppression duty was attributed to one producer** after a second shipped. The consumer-config
  reference had "the audit reports every suppressed finding"; a targeted run reports them too, on
  the narrower terms the merge clause sets.
- **A count and a modifier.** The baseline model said "Two rules bind the run directly" above three,
  and the README row this chain added attached "to the memory tier" to the inline summary as well as
  the artifact, when the summary is emitted to the conversation and written nowhere. The README's
  "Both files the plugin writes" is now "writes without asking", since the confirmation-gated
  concern-file write is a third.

## [0.4.3]

### Fixed

- **The README still carried the unqualified read-only claim `0.4.2` corrected in the skill
  description**, and stated it more strongly: "the only skill that changes anything" of `realign`,
  and "everything that changes the repo happens through" it. Both are false against the placement
  binding, which records a confirmation-gated tracked write to the consumer's concern file as "the
  one sanctioned tracked write of either producer". A reader evaluating the plugin from its README
  concluded no producer touches tracked content, then saw one offer to. The claims are now scoped to
  the surface under scrutiny, which is what they were always about, and the `justify` row carries the
  same carve-out its description does. Found by verifying the previous fix rather than by a gate;
  the parity fix had reached the description and stopped there.

## [0.4.2]

### Fixed

- **Eval 8 graded the opposite of the rule `0.4.1` had just written.** That release scoped an
  unresolved import out of `Routed-to`, on the grounds the field records a routing that actually
  happened and an import pointing at nothing was handed to no one. The eval still required both
  import lines named in `Routed-to`, on a fixture whose imports it states do not resolve, so the
  case contradicted both the lane and itself: a run following the new rule failed it and a run
  violating the rule passed. The imports now belong in the row's prose, with the skill file's
  always-loaded part kept as the contrast, since that one really was routed.
- **Eval 14 repeated the defect `0.4.1` fixed in eval 2.** It reuses the decision-record fixture,
  for which two other cases establish that a correct run must ask the operator before writing
  UNPROVEN, and supplied no answer. The correct run therefore asks, stops, emits no verdict, and
  fails the case's own requirement that it emit a full report including the verdict. The prompt now
  supplies the answer, as eval 2's does.
- **The skill's description advertised unqualified read-only** while the lane can make the
  ask-gated tracked write of the resolved artifact home, which the placement binding asserts each
  producer discloses. The sibling walking lane already carves this out; this one now does too.

## [0.4.1]

### Fixed

- **`justify` could not load inside a worktree-isolated session**, and this is a regression of the
  fix `0.3.7` applied to the other three skills. Its branch call sat in `## Pre-computed context`,
  which the harness runs as one shell invocation, and such a session refuses a compound command
  containing git. The call moves into a "Repository context. Gather first" body section like its
  siblings. The `|| echo` sentinel goes with it: `0.3.7` removed exactly that pattern because it
  swallows the exit status, which is the datum the branch-identity step reads, and it guaranteed the
  pre-compute line was never absent, so the skill's own escape hatch could never fire. Neither the
  pre-compute-compose gate nor any other check flags this; it was found by reading the new skill
  against its three siblings.
- **An unresolved import was directed into `Routed-to`**, a field the contract scopes to a routing
  that actually happened. An import pointing at nothing was handed to no one, so it is recorded in
  the row's prose instead, and a consumer reading `Routed-to` no longer looks for a neighbor skill
  that was never named.
- **The placement binding still described three consumers and one producer.** Its detached-checkout
  consequence named `audit`, `realign` and `delta` while asserting four skills read it, so a reader
  concluded the new lane was unconstrained; and it attributed the ask-gated concern-file write to
  the audit alone after a second producer began running the same rung order.
- **The lane binding stated a measurement of this repository as though it were the consumer's.** It
  gave a ranked-candidate precision figure counted here, in a document that loads inside someone
  else's tree, where it reads as a fact about the tree in front of the reader. The claim is now the
  general one the number supported.

### Changed

- **Four evals added and two tightened**, closing coverage gaps in what the lane's own suite grades.
  Nothing exercised the targeted-run merge clause, which is the reason the schema-2 contract exists,
  so a run that closed every prior finding in a layer it never walked passed the whole suite. Nothing
  exercised either write refusal, the detached checkout or the unrecognized schema, though the
  sibling lane grades both. Nothing exercised the corroboration step, so presenting a raw age ranking
  as candidates passed. The line-widening case permitted widening to the whole file on a judgment the
  body does not grant, and its fixture's line sits under a heading, so an incorrect run passed; and
  the full-row case shared a fixture with the case that asserts the operator must be asked first,
  while supplying no answer, so a correct run asked, stopped, and failed it.

## [0.4.0]

### Added

- **`justify`, a third lane skill.** `/overengineering:justify <target>` applies the plugin's
  scrutiny method to whatever single artifact you point at, against a two-part test: was there a
  reason for this when it was built, and does that reason still hold today. It takes a path, a
  `path#heading`, or a kind-prefixed identifier; a line or comment target widens to its enclosing
  heading or file and the report's first line says so. It is read-only, reports before it discusses,
  and never applies a remedy. With no target it never sweeps: it uses what the session has been
  discussing, else offers to rank candidates by age and waits, else asks.
- **`context/justification-lane.md`**, the lane binding. Routing precedence first, so a target the
  enforcement lane already inventories goes to `audit` and gets no row here; then the item inventory,
  five layers with their discovery probes, evidence sources on the method's tiers, protected-class
  defaults, the lane's preflight additions, the two gates, the no-target ladder, the boundary against
  existing owners, and the limits this lane accepts.
- **A sanctioning-records probe in the shared preflight**, which both lanes run. A repetition that a
  decision record sanctions and a check maintains is never duplication to collapse, because a finding
  against it reports a working control as a defect.

### Changed

- **The findings artifact is `schema: 2`.** Five layer values for non-enforcement artifacts
  (`decision-records`, `documents`, `components`, `dependencies`, `source`), appended so the
  sort-significant enum order is preserved. A non-spine `Basis` field records whether a verdict is
  `measured`, `class-inferred`, or `unexamined`, required only on rows a schema-2 run writes, so rows
  carried forward from schema 1 stay legal. Frontmatter gains `mode` and `targets`, and a
  targeted-run clause governs the merge rules so a pointed run never closes a finding it did not
  fully examine. Closing takes every site in `targets`; refreshing a verdict or a suppression
  disposition takes any one of them, so a finding binding two artifacts is not frozen by a lane that
  points at one at a time. That clause defines target membership on the sites a run actually
  derived rather than on a matching path string, because a target naming a heading matches no site's
  surface and a target naming a file or directory would otherwise sweep in sections nobody opened.
  Finding ids gain a producer segment, an `artifact-item` claim, a `package:<ecosystem>/<name>`
  prefix, and a heading locator; a routed target produces no id and no row.
- **Re-read before write is now a producer obligation on every writer**, stated in the contract
  rather than in one lane. Two producers write one file, and a merge against a copy loaded earlier in
  a run drops the other's rows with no closure record, since a closure row is written only for a
  layer the run walked and the two producers walk disjoint layers.
- **The contract's obligations table carries a column per skill**, including the second producer, so
  the schema refusal, the branch refusal, the missing-artifact behavior and the evidence-availability
  duty are stated for it rather than inferred.
- **`realign` presents a `justify`-producer row, judges it, and never remediates it here**, naming
  the owner from the lane's boundary and offering no rung, because its rollback ladder is
  enforcement-shaped. The operator still decides such a row: `REJECTED` records a keep and earns its
  durable judgment entry, and `DELEGATED-EXTERNAL` stays available where custody is upstream. What is
  withheld is the ladder, not the decision. One eval covers the presentation and the withheld rung;
  the disposition half is stated in the skill body and not yet graded.
- **`delta` reports this lane's layers as not walkable rather than not walked**, since it composes
  `audit` and no cycle at any scope will compare them. `Basis` stays outside the spine and never
  enters the diff.
- **`audit` writes `schema: 2` and `mode: walk`**, and accepts either schema on read.

## [0.3.8]

### Changed

- audit, delta, realign: each description names its intent categories with a few exact phrases instead of listing seven to ten near-synonyms.
- delta: the baseline-model reference drops "that reason is unchanged"; the `queue_route` default is stated as the current rule rather than a warning against flipping it back; the recurring-wiring pointer to the scrutiny method resolves through `${CLAUDE_PLUGIN_ROOT}` instead of a relative path that lands on nothing; the run-states and recurring-wiring references require the audit's normalize-then-validate steps before a logical ref may key a home, so both lanes derive the same home from the same value.
- realign: the no-identity refusal no longer attributes a `HEAD` artifact to an older audit.
- evals: audit cases 10 and 11 and realign case 7 assert the body's failed branch call and its exit status instead of the pre-compute sentinel the bodies no longer carry; realign case 8 matches the reworded refusal.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.3.7]

### Fixed

- **`audit`, `delta`, `realign`:** the git pre-compute lines moved out of `## Pre-computed context`
  into a "Repository context. Gather first" body section of individual Bash calls, one command per
  call, each `head` bound kept inside its command and a failure read as an unknown value. The
  harness composes a skill's whole pre-compute block into one shell invocation, and a
  worktree-isolated session refuses a git-bearing compound command, which blocked these skills from
  loading inside a worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute
  lines stay where they were. The branch call fails with no output on a detached checkout instead of
  printing a sentinel string, so the steps that read the sentinel now read the exit status, and
  delta no longer describes its block as deliberately one line.

## [0.3.6]

### Changed

- **`audit` skill-listing entry tightened.** It was among the marketplace's ten largest listing
  entries. The description now folds the surface list into a parenthetical and merges the
  read-only sentences while keeping every quoted trigger phrase, the layer and `unattended`
  arguments, and the `Not for` and sibling disambiguation. Claude Code truncates the combined
  `description` and `when_to_use` text at 1,536 characters in the skill listing, and the shared
  listing budget scales at 1% of the model's context window, so every character an entry spends
  is a character another skill's description cannot. Hook-performance program, phase 6 (skill
  listing budget).

## [0.3.5]

### Changed

- **`reference/artifact-protocol.md` synced to protocol version 3** (topic-docs contract v3.0.0
  flip): `INDEX.md` joins the memory-tier artifact kinds, topic slices are recursive, and entering
  a slice follows the contract's read-first binding (cited, not restated). Copy stays
  byte-identical to `docs/PLUGIN-ARTIFACT-PROTOCOL.md`.

## [0.3.4]

### Changed

- **Authoring-doctrine pass over `README.md`, `skills/delta/SKILL.md`.** Fixed pointers and cross-references that did not resolve; sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.3.3]

### Changed

- **Long reference files carry a `## Contents` index.** 2 reference files in this plugin gained one.

  The predicate is `audit-progressive-disclosure`'s own: a reference file over 300 lines with no
  table of contents, which both official sources agree on by that length. Scope came from the
  detector's tier classification rather than a line count, so `SKILL.md` files are excluded by
  construction: they are invocation tier, not the on-demand reference tier the rule names. Files
  with fewer than five H2s were held out, because a three-row index on a long file earns nothing and
  the doctrine offers a grep recipe instead. Purely additive, with anchors generated from each
  file's own headings and verified to resolve. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.3.2]

### Changed

- **`delta`'s baseline model and non-error run states move to `context/`.** 149 of the body's 480
  lines were conceptual reference, read once to understand a mechanic and never re-executed as a
  step of the run. `context/baseline-model.md` owns what the delta is computed against and the
  bootstrap cycle; `context/run-states.md` owns the detached checkout, the missing baseline, and
  the unwalked layer. Both open with a table of contents over their own sections. Docs-hygiene
  sweep, L2-progressive-disclosure.

## [0.3.1]

### Changed

- **Instruction-surface de-slop (#2891, overengineering cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.3.0]

### Fixed

- **Logical-ref fallback is now a git branch name, not an arbitrary string.** An environment
  value used as the detached-checkout identity is normalized (`refs/heads/main` → `main`) and
  refused unless `git check-ref-format --branch` accepts it, so `..` cannot slug into a
  path-escape and a later attached `realign` on `main` finds the same home. No-checkout is a
  walk-stop; detached-in-a-repo still walks and, when nothing is persisted, the inline summary
  lists every finding rather than a capped top list.

- **`audit` and `realign` gave a detached checkout a branch identity, collapsing every ref onto one

- **`audit` and `realign` gave a detached checkout a branch identity, collapsing every ref onto one
  (#3149).** Both skills precomputed the branch with `git rev-parse --abbrev-ref HEAD`, which answers
  the literal string `HEAD` when HEAD is detached, the ordinary shape for a scheduled CI runner.
  Three failures followed, all silent. `audit` wrote `branch: HEAD` into the findings artifact, so the
  artifact carried an identity that is not a branch. `realign`'s branch-match refusal compared `HEAD`
  to `HEAD`, passed by construction, and could execute one ref's findings against another ref's
  surface, in the plugin's only mutating skill. And the `<branch-slug>` home key resolved every
  detached ref to the same directory, so unrelated runs shared one artifact. Both precomputes now use
  `git symbolic-ref --quiet --short HEAD`, which fails rather than inventing a name, matching the
  `delta` lane that already resolved identity this way; all three skills now agree on one contract.
  Where the identity does not resolve, each lane prefers a logical ref if the environment supplies one
  naming a branch, with no vendor's variables named or assumed, and otherwise declines: `audit`
  persists no findings artifact at all and says so while still walking and still emitting its inline
  summary, and `realign` refuses, both when its own checkout has no identity and when the artifact it
  finds carries `branch:` absent, empty, or `HEAD`, never reaching the degenerate comparison.

### Changed

- **The artifact contract states the unresolved-identity case.** `context/findings-artifact.md` now
  documents `branch:` as resolved with `git symbolic-ref` and never the literal `HEAD`, adds a
  "No branch identity, no artifact" section, and carries a per-skill obligations row for the
  condition. That section argues why omitting the key is deliberately not the remedy: an artifact
  whose identity cannot be established is one `realign` must refuse anyway, so writing it only moves
  the failure later.
- **The home-key binding states what happens when no identity resolves.**
  `reference/topic-docs.md` now records that an unresolved branch identity keys no home at all and
  does not run the rung order, and rejects each substitute on its own terms: `HEAD` is one directory
  for every ref, a commit sha is a fresh home every commit that never resumes, and a fixed literal
  such as `detached` is `HEAD` under another name.
- **Identity resolution is a body step, not only a precompute.** A worktree-isolated or dispatched
  executor may decline to inject the precomputed context block entirely, and that is the same
  `unattended` context where a detached checkout is most likely. Both `audit` and `realign` therefore
  state the resolution command in the step that uses it and treat the precompute as a convenience
  that may be absent. Without this the fix would verify green on an attached local checkout and do nothing in
  the environment the bug actually lives in.
- **`delta`'s account of the same condition no longer contradicts the audit's.** That lane's detached
  section closed with "the audit still runs, exactly as it otherwise would", written when `audit`
  still persisted on an unresolved identity; it now records that no artifact is written on such a
  cycle, and its step 4 says the post-run artifact it would otherwise read is absent. The lane's
  behavior is unchanged. What changed is the statement that had been made false by the audit's fix.
- **The report shape covers the run that writes nothing.**
  `skills/audit/context/report-template.md` owns the read-only disclosure line, and previously
  hardcoded the form naming a resolved path and declared the artifact written "always". It now carries
  the no-artifact variant, so a run following the document that owns output shape does not announce a
  file it did not write.

### Notes

- **No other plugin in this marketplace exhibits the `HEAD` identity-collapse.** The repo-wide
  precompute boilerplate uses `git branch --show-current`, which returns an empty string on a detached
  checkout rather than `HEAD`. The literal `git rev-parse --abbrev-ref HEAD` form survives at seven
  occurrences across six files outside this plugin: `claude-ops`' two skill-usage telemetry hooks,
  `source-control`'s `babysit-prs` parking-branch capture and `worktree` current-branch display, and
  three test-scaffolding sites in `guardrails`' `stale-path-verify.test.sh` and `source-control`'s
  `worktree-create.test.sh`. None of them compares the value against a stored identity to decide
  whether a mutation may proceed, which is the specific failure fixed here. `babysit-prs` is the
  closest call and is still a different defect class: its captured value parameterizes a same-session
  `git checkout` rather than an identity comparison, so a detached capture fails to restore the
  starting commit instead of authorizing another ref's work. All are left as-is deliberately.
- **One neighbor has the same shape under a different string, and is out of scope.**
  `mutation-testing:audit` documents `branch:` as `git branch --show-current` verbatim
  (`skills/audit/context/persist-findings.md:202`) and ships no script guarding the empty result, so a
  detached run there writes an empty identity that compares equal to itself. Three sibling
  findings-writers (`ai-slop`, `docs-hygiene:audit-noise`, `claude-config:audit-instructions`) already
  guard that case in their `emit-findings.sh` and exit rather than persist. Recorded here rather than
  fixed: the issue this release closes is scoped to this plugin.

## [0.2.2]

### Added

- **Product-code lane specification (#2897).** `context/product-code-lane.md` supplies the four
  things `scrutiny-method.md` asks a lane for, for code-level overengineering in product code:
  the item inventory (the abstraction, never the file), an eight-layer vocabulary with discovery
  probes (`single-implementation`, `extension-points`, `configuration`, `generality`, `layering`,
  `speculative-api`, `dead-branches`, `premature-async`), the evidence sources mapped onto the §2
  tiers, and protected-class defaults extending §7 (published API surface, serialization and wire
  formats, concurrency primitives, error-containment boundaries, testability seams). It names the
  lane's signature tier-2 probe, whether the second implementation ever arrived, which is what makes
  speculative generality checkable as a falsified prediction rather than a matter of taste, and
  documents the boundary against `/simplify`, `code-tidying`, and `architecture:improve` as three
  operational handoffs. The document is a specification ahead of its skill; no skill or behavior
  changes in this release.

### Changed

- **`scrutiny-method.md` points at the second lane.** Its "Lane binding" section previously
  forward-referenced "a future product-code lane" with nowhere to go; it now links the specification
  and the ADR recording the lane's shipping shape.

## [0.2.1]

### Fixed

- **The findings artifact's `date:` field was justified by a property it cannot have.**
  `context/findings-artifact.md` argued the field as "Colon-free UTC, **Windows-safe**, lexically
  sortable". Windows-safety is a *filename* property, since a colon is illegal in a Windows path
  component, and is meaningless for a field written *inside* a file; this contract fixes one
  stable filename per home (`findings.md`) and deliberately rejects a timestamped one, so there is
  no filename here for the claim to attach to either. The row now argues the format on what is
  actually true of it: compact, unambiguous about its zone, and lexically sortable, so string order
  is chronological order. **The format is unchanged.** ISO-basic `YYYYMMDDTHHMMSSZ` is valid
  ISO-8601 and this artifact is not a detector-findings adopter, its only consumer being
  `/overengineering:realign`, so nothing obliges it to match any neighbor's extended form, and a
  wrong rationale is not grounds to move a contract that works. Documentation only; no consumer
  reads the rationale cell.

## [0.2.0]

### Added

- **`delta`, the recurring lane the findings artifact was designed for (#2898).** A third,
  read-only skill: it composes `overengineering:audit` over the same layer scope, compares the
  resulting findings spine against the baseline the previous cycle left behind, captures a fresh one
  for the next, and reports **only what moved**, meaning new clutter, verdict moves, closures, and
  status changes, instead of re-serving the whole surface every cycle. The
  artifact's stable spine was given its diffable line format for exactly this consumer, and the lane
  reads the spine alone: prose is recomputed fresh every run, so comparing it would report model
  noise as change.
- **The baseline is the previous cycle's post-audit spine, stated as the mechanic the lane depends
  on.** Two things have to be right and each fails silently alone. A spine must be *persisted*,
  because the artifact is rewritten in place, per layer, as the audit walks. **After an audit has
  run there is nothing left to diff against**, so "audit, then diff the file" is not available and a
  memory-tier `spine-baseline.md` sibling is mandatory. And it must be captured at the **end** of a
  cycle, from the post-audit artifact: `Status` is written by realign, a human runs realign *between*
  cycles, and the audit carries every non-new status forward untouched, so a start-of-cycle capture
  would already hold the new status and the status-change class could never fire. A pre-audit capture
  survives only as an explicitly named **bootstrap**, a home with an artifact and no baseline yet,
  which cannot observe a status change and says so, while the next cycle can. A maintainer who breaks
  either half gets no error, just a silently useless lane, which is why the mechanic is a contract
  clause in both the skill and `context/findings-artifact.md` rather than an implementation detail.
- **A detached checkout is never given a branch identity.** `git rev-parse --abbrev-ref HEAD` answers
  the literal `HEAD` when detached, the ordinary shape for the scheduled runners this lane targets,
  which keys every ref to one home and compares equal to itself, so the branch-match guard would
  accept another ref's spine as this ref's baseline and report cross-ref differences as deltas. The
  lane's precompute uses `git symbolic-ref`, which fails rather than inventing a name; the run then
  prefers a logical ref where the environment supplies one (no CI vendor's variables are named or
  assumed) and otherwise declines to compare **and** declines to capture, saying why.
- **A noise budget with per-class rules, not a judgment gesture.** Each delta class is disposed as
  list, count, or omit: new findings list on retirement-direction and capped verdicts and count
  otherwise; new `UNPROVEN` findings list only the head of the audit's own carry-cost ranking, since
  an evidence desert produces them in bulk; verdict moves on unjudged findings list only when they
  cross the keep/retirement boundary, touch `FLAG-FOR-HUMAN`, or enter or leave `UNPROVEN`; closures
  list when unexpected and count when the prior status was `REALIGNED`; member moves under an
  unchanged container count. A volume cap bounds the whole report, and **a quiet cycle is one line**,
  the anti-nag property the lane exists to hold. Evidence-only change is declared **out of scope by
  construction**: evidence is prose, a spine comparison cannot see it, and no threshold makes it able
  to.
- **`delta_noise_budget` in `reference/consumer-config.md`**, seven keys with types and defaults, in
  the ordinary **refinement** cascade class with the classification justified in the doc: no key can
  remove a finding from the artifact, change a verdict, suppress a judgment, or weaken the protected
  cap, so none carries the hazard that puts `protected_categories` and `suppressions` in the
  policy-floor class. Two delta classes are deliberately not keys at all. A verdict that moved under
  a **carried-forward judgment** (merge rule 5) and a **status change** are always surfaced, and no
  layer can weaken either. `queue_route` defaults to `inline`: the durable tracker route is **opt-in**
  because `work-items:track` refuses to file on inferred intent, and an operator setting the key in
  tracked config is the explicit, recorded authorization that gate requires, one an unattended
  scheduled cycle has nobody present to give.
- **Recurring wiring documented, adopted nowhere.** `skills/delta/context/recurring-wiring.md`
  carries four consumer-agnostic shapes, a fixed-interval loop, a headless scheduled task, a CI
  schedule, and a recurring tracker item, each with its trade, including the observation that a
  scheduled CI lane *is itself* an enforcement-surface item this plugin's own audit will later judge
  on carry cost. The plugin ships no schedule of its own: a cadence is the consumer's ratified
  decision, not something a plugin adopts on install.

### Changed

- **`context/findings-artifact.md` gains the spine-capture obligation (#2898), additively.** A new
  section names the end-of-cycle capture timing, the `Status` reason behind it, the one sanctioned
  pre-audit bootstrap, and specifies the `spine-baseline.md` sibling as
  `type: overengineering-spine-baseline`, deliberately neither `overengineering-findings` nor
  `review-findings`, so `realign` never reads it and no fix relay can locate it. `schema` stays `1`
  and no merge rule changed; the doc's forward reference to "a future delta lane" now names the
  shipped one, and its obligations table records that `delta` is a third **reader** and no writer,
  least of all of `Status`, which stays realign's alone.

### Contracts

- **Read-only always, and realign is never entered.** The delta lane never invokes or enters
  `overengineering:realign`, not on a verdict that moved, not on a finding an earlier run accepted,
  and not when the operator asks for it mid-run. Realign's per-item gate needs a human present at the
  moment the item is shown, and a lane that can run on a schedule has nobody to give one. Verdict
  changes **queue**: always in the report's `## Queued for the human` section. They also queue as one
  reused item per branch that a quiet cycle never touches, that drops a row the human has already
  dispositioned, and that the lane never closes. That second route is **opt-in** on a tracked
  `queue_route: auto` and then presence-gated on a reachable work-item tracker, with the report
  section as the named inline fallback. The opt-in is the authorization, not a verbosity preference: `work-items:track` will not
  file on inferred intent, so an unset key means report-only.
- **No baseline is a first-class state, not an error.** A fresh container, a removed worktree, a
  branch switch, or an artifact whose `branch:` frontmatter names another branch all mean there is no
  prior spine. The lane says "no baseline; this run establishes one", reports nothing as a delta, and
  points at the composed audit's own inline summary rather than producing a second full-surface view.
  An unrecognized `schema:` is a stop instead, per the artifact contract's closed rule.
- **A layer-scoped cycle is never a clean bill of health.** Findings in a layer absent from this
  run's `scope` were carried forward untouched by merge rule 4; they contribute to no delta class and
  are named once as a coverage line with their count, never as unchanged-and-checked, and never as
  closed.

## [0.1.1]

### Changed

- **`realign`: the movement-composition table names the Skill tool (#3002).** The paragraph above
  the `Movement | Composition | Inline fallback` table now states once that every skill in the
  `Composition` column is invoked via the Skill tool. Wording only: the presence gates, the
  inline fallbacks, and the say-which-one-ran rule are unchanged.

## [0.1.0]

### Added

- **Initial release.** A plugin that audits an existing enforcement surface under an
  evidence-earned-keep verdict model, and realigns to the simplest adequate solution behind an
  explicit per-item human gate. The surface is agent hooks and standing instructions, repository and
  version-control hooks, CI lanes and gate scripts, branch protections, forge apps, and declared
  external integrations. Two single-purpose skills ship: `audit` reports and never mutates (the
  marketplace's `audit` verb contract);
  `realign` is the only skill that changes anything, and only on explicit per-item acceptance.
- **`context/scrutiny-method.md`, the shared scrutiny method**, stated once and restated by neither
  skill. Verdicts are argued in **cost of carry**, never cost to build. A tiered evidence taxonomy
  (runtime records → version-control/CI history → incidents → operator attestation → documentation as
  *claims to verify*) makes every verdict cite an empirical source or class itself UNPROVEN, and
  distinguishes evidence that is **silent** from a tier that is **unavailable**. Liveness is three
  independent questions, source posture, wiring, and runtime enforcement, with the generic
  false-green failure modes that pass one while failing another. Intent is reconstructed rather than assumed,
  with a checkpoint question when the run is attended and an `OPEN-INTENT` row when it is not; "I
  don't know" is an accepted answer that routes the item to the empirical track. Rediscovery
  re-solves the reconstructed problem native-first with a dated tech-drift check. Also carries the
  verdict ladder, the UNPROVEN triage rules, the YAGNI scope boundary, the three-rung rollback
  ladder, and the ownership resolution order.
- **Protected classes with a FLAG-FOR-HUMAN cap.** Security-class artifacts are fully audited and
  their evidence reported; what is capped is the recommendation. A retirement-direction verdict on
  one is emitted as FLAG-FOR-HUMAN carrying the verdict it would have been; keep-supporting evidence
  is never hidden by the cap; UNPROVEN on a protected item stays UNPROVEN and never enters an
  ablation batch; and where protection status is uncertain the item is treated as protected. The
  intentionally-dormant class, which covers kill switches, break-glass paths, and circuit breakers,
  is exempt from inactivity-based retirement outright, since never having fired is its designed
  steady state.
- **Every threshold is labeled an analogical transfer.** No published source states a retirement
  threshold for enforcement surfaces, so the shipped rows are transfers from alerting and
  feature-flag literature. Each carries its source, its own author's qualifiers, and the transfer
  label verbatim; a threshold cited without its label is a contract violation rather than a style
  slip. The categorical "no downstream consumer means retire" claim is recorded as **refuted** so it
  is not re-derived by a later reader.
- **`context/findings-artifact.md`, the audit → realign contract.** One markdown file is the whole
  interface between the two skills: frontmatter (`type: overengineering-findings`, `schema`, `date`,
  `scope`, `branch`), a fixed ten-value layer vocabulary, content-hashed finding ids derived exactly
  as the finding-suppression convention derives them, a stable total ordering, and a **stable spine /
  free prose split**: the machine-comparable fields are line-formatted so a diff across runs
  compares them alone, while evidence and reasoning prose are recomputed freely. Re-run merge
  semantics carry operator judgments forward by stable id while recomputing every verdict, and a
  verdict that changed direction underneath a judgment is surfaced rather than applied. Partial
  artifacts are valid, so an interrupted walk leaves a checkpoint.
- **The artifact is deliberately not the auto-applicable review-findings kind.** That kind is located
  by frontmatter alone and is auto-applicable by construction; routing consent-gated realignment
  through a fix relay would launder the per-item human gate. The boundary is stated once, with its
  consequences, so it is not re-litigated one field at a time.
- **Consumer configuration rides a tracked config-cascade concern file, not `userConfig`.**
  `.claude/overengineering.md` carries the protected-categories set, threshold overrides, the
  observation window, and optional suppression entries. The protected-set and suppression keys sit in
  the cascade's policy-floor class, so the team-tracked layer wins a direct conflict, personal layers
  may extend or tighten only, and a personal contribution is named in the report. This is because a
  gitignored overlay silently emptying the protected set would recreate the exact hole that
  disqualified `userConfig` as a repository coordination surface. Emptying the set stays possible
  through the tracked layer, spelled one category at a time so the review diff names each protection
  being dropped. Keys, defaults, and per-key merge forms are owned by `reference/consumer-config.md`.
- **`reference/topic-docs.md`, the findings-artifact home.** Memory tier, concern-scoped,
  branch-keyed (`.work/overengineering/<branch-slug>/findings.md` by default), never committed, and
  rewritten in place rather than deposited as a timestamped sibling. The artifact is ephemeral by
  design; judgments that must outlive a branch switch are persisted as tracked suppression entries
  instead.
- **`reference/artifact-protocol.md`**, the marketplace's shared lifecycle artifact protocol,
  byte-identical to the canonical copy, covering the missing-prerequisite stop `realign` performs
  when no findings artifact exists.
- **`overengineering:audit`, the read-only surface walk.** Bare invocation walks the enforcement
  surface, applies the scrutiny method, and emits the findings artifact; it disables, edits, and
  deletes nothing, and says so in its opening line. The single write is the artifact at its
  memory-tier home, which is the deliverable rather than a change to the repository. Two arguments
  shape a run: a **layer scope** (one or more values from the artifact's layer vocabulary), because a
  mature surface runs past a hundred items and does not fit one context window, and layer-scoped
  passes compose through the artifact's re-run merge semantics; and **`unattended`**, which selects the
  `OPEN-INTENT` disposition for low-confidence intent. Attended is the default, and the mode is never
  inferred: the harness gives a prose skill no reliable probe for whether a human is watching, so a
  dispatched or scheduled caller owns the flag.
- **`skills/audit/context/surface-walk.md`, the lane's inventory, probes, and evidence sources.**
  A layer-by-layer walk in the artifact's enum order, each layer carrying its discovery probes and the
  evidence tiers actually available in it. A **shallow-clone probe** runs before layer one, because a
  shallow checkout makes version-control history *unavailable* rather than silent and every UNPROVEN
  verdict resting on history has to cite the missing tier by name. The artifact is **written per
  layer** as the walk proceeds, so a context-exhausted run leaves a checkpoint with its completed
  layers persisted rather than nothing. Verdicts are container-level by default; a container that
  aggregates several independent checks, and whose own definition carries the member list, gets
  per-member sub-verdicts inside the finding's body, drawn from mechanical composition evidence and
  never from a member list synthesized by reading behavior. Branch protections and forge apps read through a forge API when one is
  configured, through policy-as-code where the consumer manages protections declaratively, and
  otherwise emit identified rows marked unreadable rather than inferring a rule that was never read.
- **`skills/audit/context/report-template.md`, three output layers, one source of truth.** The
  findings artifact is authoritative; the inline terminal summary is always printed and is a view of
  it rather than a second record; the rendered HTML view is presence-gated on the visualization
  plugin with a documented fallback of skipping it, because a hand-built substitute would be a third
  record to keep in sync.
- **Neighbor routing, every route presence-gated with an inline fallback.** Instruction-text findings,
  contested agent-layer ablation, prospective additions, and plugin claims-versus-reality each route
  to the neighbor that owns them when that plugin is installed, and each carries a documented inline
  fallback for when it is not. The presence answer is recorded on the finding, so a skipped route is
  visible rather than silent.
- **Nine behavioral evals**, written before the skill body per this marketplace's test-first analog
  for prose skills: read-only bare invocation; a wiring claim in a header verified against the live
  registration surface; a protected item capped rather than retired; silence classed UNPROVEN rather
  than either KEEP or RETIRE; a threshold cited with its analogical label and its removal-candidate
  qualifier; unattended low-confidence intent recorded as `OPEN-INTENT`; the three liveness questions
  answered independently on a wired-but-dead-at-runtime guard; an evidence-desert repo triaged by
  carry cost into one bounded ablation batch instead of an undifferentiated UNPROVEN wall; and an
  ambiguous bypass-flag guard taking the protected tie-break.

- **`overengineering:realign`, the plugin's only mutating surface, behind a per-item human gate.**
  It consumes the findings artifact and never scans or re-judges the surface itself: no artifact at
  the resolved home is a **stop** naming `overengineering:audit` as the skill that produces one, and
  a mismatched `branch:` or an unrecognized `schema:` is refused with a visible message rather than
  guessed at. **Nothing mutates without an explicit acceptance of that finding, at the moment it is
  presented**: one finding's yes authorizes that finding only, blanket approval is declined out
  loud, silence leaves a finding `OPEN` rather than judged, and acceptance is scoped to the rung
  about to execute, so a deletion asks again after the window. Per accepted finding it drives four
  movements, interview → explore and research → plan → implement, each composing a sibling skill
  when that plugin is installed and running a documented inline fallback when it is not, with the
  presence answer recorded on the finding so a skipped route stays visible.
- **Execution follows the rollback ladder, never deletion-first.** Config-disable at rung 1 with the
  unset-means-enabled trap checked and the disable confirmed to have taken effect; observation at
  rung 2 with the window's end date written on the finding and on a durable pointer that outlives
  the ephemeral artifact; deletion only at rung 3, carrying the evidence and the observation result
  in its recorded rationale. Withdrawal is named as a normal outcome: a window that shows the
  mechanism catching something real ends at rung 1 with it re-enabled and the finding closed as KEEP. UNPROVEN
  findings route to one bounded, owner-routed ablation batch with a stated end date rather than to
  dozens of concurrent windows; protected and intentionally-dormant items never enter one, and a
  `FLAG-FOR-HUMAN` finding surfaces the capped verdict's evidence and waits for the human's own
  call. Out-of-repo custody produces a delegation artifact and `DELEGATED-EXTERNAL` with its
  pointer, never an in-repo edit, never a locally patched managed copy.
- **Realign is the artifact's only writer of `Status`**, and it writes one only as the outcome it
  names actually happens, leaving every field the audit computed untouched. A verdict that flipped
  direction underneath a carried-forward judgment is surfaced before anything else and never acted
  on. Accepted-keep judgments, `REJECTED` and `ABLATION-CONCLUDED-KEEP`, are **offered**
  persistence as tracked suppression entries in `.claude/overengineering.md`, shown in full before
  writing, written only on an explicit yes under the same per-item gate, with the `reason` in the
  operator's own words and only to the team-tracked layer.
- **Six behavioral evals**, written before the skill body: a missing findings artifact stopping with
  `overengineering:audit` named and no improvised scan; a three-finding queue where accepting item 2
  moves item 2 alone; a protected finding presented with its evidence and left for the operator
  despite a blanket approval; a RETIRE executed as a config-disable rather than a deletion; a
  thirty-item UNPROVEN pile answered with one bounded, time-boxed ablation batch; and an absent
  composition plugin taking a visible inline fallback instead of a silent skip.

- **Dry-run-driven clarifications to the aggregation and identity rules.** Three fresh-context runs
  executed the shipped skills verbatim against a real repository and surfaced ambiguities the prose
  had left to the reader; each is fixed in the document that owns it. **Aggregation:** an aggregating
  container, whether a hooks manifest, a settings scope registering hooks, or a lane whose definition
  lists its checks, **is** the finding: one spine row, one container verdict, one id, with members as
  line-formatted entries inside the finding's body in a fixed id/name/verdict shape, so member
  verdicts stay extractable while the documented cross-run diff keeps comparing container spines and
  member lines compare within a finding. The granularity rule is stated once as a cross-layer rule
  and the **item unit is pinned per layer**. For `agent-hooks` that unit is the hooks manifest per
  plugin, with its registered entries as members. A unit re-chosen per run derives different ids and
  orphans every judgment keyed to the old one. **Identity:** every site of a cross-artifact finding
  binds through the id's `sites` constituents, the spine's single-line `Artifact` carries the primary
  subject, and the body names every site; `settings:<path>` joins the closed kind-prefix set for a
  registration surface outside the repo tree.
- **Sanctioned field dispositions, merge precedence, and self-perturbation.** `Rediscovery` gains two
  dispositions, `Deferred — no tech-drift check claimed` and `Not applicable — <reason>`, with the
  dated drift check batched per lane or class rather than paid per item; `OPEN-INTENT` is stated to
  be an `Intent` value and never a `Status`, and its counts count findings, with members counted
  separately only where a run says so. Re-run merges add that the **spine is authoritative over the
  prior artifact's own prose**, so a summary contradicting its own spine is recomputed, never
  inherited, and that prose claims about statuses never outrank the `Status` spine lines. Because
  the audit appends to the telemetry it reads, the tier-1 read window is bounded at walk start and
  rows attributable to the run itself are excluded and named. The method's §9 gains a
  **minimum-observation guard**: a threshold row is never cited from an evidence window shorter than
  the threshold's own denomination, and the refusal is recorded and routed through §8.
- **Skill-body clarifications from the same runs.** `audit` distinguishes its two doc roots
  (plugin-root shared docs against skill-local lane docs) so every reference resolves, emits the
  read-only opening line immediately after the artifact home resolves, which is the first moment the
  path exists, states that the surface is everything governing work in this repository *wherever it is
  registered*, with out-of-repo registration surfaces audited under §12 custody rather than skipped,
  and documents the sanctioned write route for a delegated executor whose harness refuses a
  report-shaped filename: the file-write tool to a neutral filename in the artifact's directory, then
  a rename, never a shell content-write. `realign` names its two gates, **item acceptance** and
  **change approval**, **presents and stops** when no operator is present, records
  *"rung 1 inapplicable"* with its reason where nothing is wired to disable (a reversible non-rung
  remediation is a valid proposal; where only deletion remains, the acceptance must name the deletion,
  and an inert CONSOLIDATE copy routes the same way), and surfaces a carried judgment whenever the
  recomputed verdict changes *what the acceptance authorized*, not only when its direction flips.

### Notes on deliberate omissions

- **No `userConfig` block.** See above: the reasoning is a policy-visibility argument, not an
  oversight, and it is restated in the plugin README next to the configuration summary.
- **No score and no gate.** Verdicts are argued and cited, never summed. A score invites exactly the
  threshold-laundering the analogical labels exist to prevent.
- **No autonomous retirement, anywhere.** Every removal is human-reviewed, the rollback ladder never
  deletes first, and protected and intentionally-dormant mechanisms are excluded from ablation by
  construction.
- **Product-code overengineering is out of scope in this version.** The method's sections are written
  lane-independently. A lane supplies its item inventory, layer vocabulary, evidence sources, and
  protected-class patterns and inherits the rest, so a future code lane reuses the core rather than
  forking it.
