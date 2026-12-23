# Changelog for the Config Cascade Convention

Notable changes to the config-cascade contract. The contract is versioned by
`contract_version` (SemVer) and governs the layering axis (layer set, precedence, override
semantics, personal override naming) and, from 1.2, expression form (dedicated file vs convention doc bound
by a pointer line). Per-concern keys and schema are versioned by their own owner docs and
change independently. A change to the precedence order or the meaning of a layer is a major bump;
adding an optional layer or relaxing a rule additively is a minor bump.

## [Unreleased]

Additive (minor bump): a linked worktree reads the personal override from the main checkout, and a
surface may declare the optional org layer. The other entries below leave `contract_version` as it
is.

- **The `docs-hygiene` `exclude_paths` and root-rule rows name their current readers.** The
  `audit-noise` and `audit-encapsulation` scripts read the key through `lib/exclude-paths.sh`; the
  other three skills read it in skill text. Layers and precedence are unchanged, so
  `contract_version` stays.
- **The `bash-format` `shellcheck_severity` row names its current readers.** `lint` and
  `lint-full.sh` read the key; the row no longer lists an end-of-turn run. Layers and precedence are
  unchanged, so `contract_version` stays.
- **`work-items` retires its `verification` row and the `evidence_reviewed` fix-gate floor.**
  `/work-items:work`'s bug path no longer runs the reproduction capture check, so the plugin's
  `verification`, `verification_skills` and `bug_path.fix_gate.evidence_reviewed` keys have no
  reader; its settings row now names four fix-gate floors. Layers and precedence are unchanged,
  so `contract_version` stays.
- **Resolution algorithm step 1 names its start directory.** Absent an explicit root, every
  reader anchors at the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that
  is unset), never `CLAUDE_PROJECT_DIR` itself, hooks and lanes
  included. The anchor shapes that diverge from it are recorded as undeclared deviations.
  Layers and precedence are unchanged, so `contract_version` stays.

- **`lib/config-root.sh` anchors at Resolution algorithm step 1.** `config_root_resolve` returns
  the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that
  directory itself, never `CLAUDE_PROJECT_DIR` itself, so it and every reader that sources a copy
  leave the undeclared deviations. `contract_version` stays.

- **An optional org layer, `<home>/<concern>.org.yaml`.** It sits between `userConfig` and team,
  holds an organization baseline a sync writes into every repository, and is never edited in place.
  A surface reads it only when its Implementers row declares how the team file merges with it.
  `code-tidying` (`comment-policy`) is the first reader: lists concatenate org entries first, and the
  team file may tighten the org `comment_lint` and `comment_posture`, never loosen them. Adding an
  optional layer is a minor bump.

- **The `code-tidying` comment policy keys read `<home>/comment-policy.yaml`.** `comment_lint`,
  `comment_adr_dir` and the three lint lists move from `code-tidying.yaml` to the team file
  `<home>/comment-policy.yaml`; `comment_posture`, `comment_keep_list` and `class_c_max_lines`
  move there and to the personal override `<home>/comment-policy.local.yaml`, and get a row of
  their own. A key a layer's comment-policy file does not set is still read from the same layer's
  code-tidying file, with a warning on every run, under retirement records `code-tidying-r001` and
  `code-tidying-r002`, until a later change removes the read. The layering axis is unchanged, so
  `contract_version` stays.
- **The `standards` concern file is on the location axis.** It moved from `.claude/standards.yaml`
  to `docs/conventions/standards.yaml` (standards contract 2.0.0), so the `standards` row names the
  new file and it leaves the list of `.claude/*` team-layer paths. The layering axis is unchanged,
  so `contract_version` stays.
- **The `rendered-views` row covers `branding` in plain ADR 0075 order.** Alongside `medium`
  (which keeps its declared publish trust walk), `docs/conventions/rendered-views.yaml`,
  `docs/conventions/rendered-views.local.yaml` and the plugin's `branding` `userConfig` option
  resolve `branding` per key in plain personal-override > team > `userConfig` > default order,
  validated against `SCHEMA` in `lib/view-registry.mjs` and resolved by `lib/view-settings.mjs`
  (including `--team-ref`). The layering axis is unchanged, so `contract_version` stays.
- **A linked worktree reads the main checkout's personal override.** Git does not copy an ignored
  file into a linked worktree, so every personal value was lost there. `lib/config-cascade.mjs`
  now reads `<main checkout>/<home>/<concern>.local.<ext>` when the worktree has no personal file
  of its own; a worktree's own file is read instead, never merged with the main checkout's. The
  symlink and outside-the-project guards apply to the main checkout's file. The plugins that carry
  the synced copies record it in their own changelog fragments.
- **Per-hook `<name>_enabled` keys are a declared deviation.** A set `userConfig` value beats the
  team layer for that user, and the team value is the default for users who set none
  ([hook-enablement](../hook-enablement/README.md), ADR 0131). The contract's order for every other
  key is unchanged, so `contract_version` stays.
- **The `overengineering` row reads `<home>/overengineering.yaml`.** The team file moves to the
  convention home with a schema and the personal override to `<home>/overengineering.local.yaml`;
  the plugin keeps no user-global file. Each old `.claude` file is still read, with a warning,
  until the new file for its layer exists, and a later change removes those reads. The plugin
  leaves the later-adoption list. The layering axis is unchanged, so `contract_version` stays.
- **The `bugs` row reads `userConfig` and `docs/conventions/bugs.local.md`.** Its per-person
  gotchas come from the file the `gotchas_file` option names, and its personal override moves from
  `.claude/bugs.local.md` (retirement record `bugs-r001`). Both old files are read while the new
  file for their layer is absent, with a warning on every run, until a later change removes the
  read. The layering axis is unchanged, so `contract_version` stays.
- **`instruction-placement` moves to the location axis.** Its row names the team file
  `<home>/instruction-placement.yaml` and the personal override `<home>/instruction-placement.local.yaml`,
  with no `userConfig` option and no user-global file; the old `.claude/` and `~/.claude/` paths are
  still read, with a warning, until `/instruction-placement:setup apply migrate-config` moves them
  (#18012). It leaves the not-yet-migrated list. The layering axis is unchanged, so
  `contract_version` stays.
- **The `docs-naming` row reads `userConfig`, not `~/.claude/docs-naming.json`.** Its per-person
  layer is the `file_names` option; the old user files are read only while it is unset or invalid,
  with a warning, until a later change removes the read. The layering axis is unchanged, so
  `contract_version` stays.
- **`locations.md` lists where plugin config lives.** One editable page of the four layers, the
  `.local` naming and the paths outside the contract, pointing at this README's sections. Plugins
  that teach a config location carry a generated copy at `reference/config-locations.md`. The
  layering axis is unchanged, so `contract_version` stays.
- **`plugin-quality` gets a `standards_repo` row.** A team-only key in `<home>/plugin-quality.yaml`
  beside `verification`, read by the auditor agent; unset resolves no standards repository.
- **`improvement` and the `architecture` `improve` object get Implementers rows.** `improvement`
  declares `find_open_item_cap` as a `lowest-value` policy floor, and `architecture` (`improve`)
  records the later-layer settings `improve-settings.mjs` reads. Both also get root-rule rows. The
  layering axis is unchanged, so `contract_version` stays.
- **The `verification` rows resolve `light` by default.** Each plugin's `verification` row says no
  value resolves `light` and an invalid value or unparsable file resolves `standard`, following
  the verification-level contract. The layering axis is unchanged, so `contract_version` stays.
- **A plugin's config is named by its file, not called a surface; a cascade level is a scope.**
  The contract and its consumer gotchas say config file, plugin or scope where they said config
  surface or tier (#13193), and `### Root rule by surface` is `### Root rule by plugin`. Wording
  only: the layer set, precedence and every behavior are unchanged, so `contract_version` stays.
- **The personal layer is called the personal override.** The contract, its consumer gotchas,
  `docs/conventions/config-cascade` and the shared lib (`config-cascade.mjs`, `view-settings.mjs`,
  `setup-apply.mjs`, `config-root.sh`, `resolve-convention-pattern.sh`) say personal override where
  they said overlay or personal overlay, matching the medium resolver's notices (#13187). The
  exported `overlayApplies` is `personalOverrideApplies`, and view-settings' and setup-apply's
  printed text changed with it. Wording and one rename only: the layer set, precedence, the
  `.local.` file names and every behavior are unchanged, so `contract_version` stays. The plugins
  that carry the synced copies record it in their own changelog fragments.
- **`planning`'s interview page settings move onto the ADR 0075 scopes.** The `interview_page`
  keys are read from `<home>/planning.yaml` and the personal `<home>/planning.local.yaml` by
  `surface/interview_server.py`, with no `userConfig` option; the planning Implementers and
  root-rule rows say so, and `.claude/interview-surface.json` leaves the location-axis list. That
  file now gives a one-time notice naming each key's new place; it never supplies or prints a
  value.
- **`rendered-views` moves onto the ADR 0075 scopes, and its row stops saying it conforms.** The
  Implementers row now names the team file `docs/conventions/rendered-views.yaml`, the personal
  override `docs/conventions/rendered-views.local.yaml` and each view lane's `medium` option, and
  declares the publish trust walk as a deviation from later-layer-wins: a branch-writable layer can
  keep a view local but never publish it. `lib/config-cascade.mjs` gains `readLayers`, each layer's
  own values unmerged, which `lib/view-settings.mjs` uses; `resolve()` is unchanged. The root-rule
  row moves `rendered-views` from prose only to implements, and its `.claude/` surface leaves the
  location-axis list.
- **`code-tidying` (`upkeep_*`) joins the Implementers and root-rule tables.** Its upkeep keys live
  in `<home>/code-tidying.yaml`, team layer over the default, with no `userConfig` option and no
  overlay.
- **`bugs` and `harness-config` (`audit-pass`) drop their one-release team reads.** The Implementers
  rows no longer name `.claude/bugs.md` or `.claude/audit-pass.md`: the team layer is the
  `docs/conventions/` file alone.
- **`source-control` commit-convention enforcement gains a fallback-only personal layer.** The
  Implementers row records that the enforcement resolver reads `subject_pattern` from a git-ignored
  `docs/conventions/source-control.local.yaml` only where the team tracks none, never merged with a
  team pattern.
- **`adhd` and `harness-config` (`audit-automation-gaps`) join the Implementers table.** Each reads
  `time_units` from the plugin's `userConfig` option and a team file, no-floor, later layer wins.
- **`work-items` gains `ai_disclaimer`.** The Implementers row, renamed `work-items` (settings
  keys), adds the key beside the triage keys; this repository's `docs/conventions/work-items.yaml`
  now exists and sets it `false`.
- **`knowledge` gains Implementers and root-rule rows.** Its `upstream_records_dir` key lives in
  `<home>/knowledge.yaml`, with no `userConfig` layer and no overlay, and a per-run `--out`
  argument over it.
- **`corrections` (`findings-buffer`) gains a user-scope adapter binding.** Its Implementers row
  declares two `userConfig` options, outside the file schema and read from user and managed
  settings only, that bind a repository's own adapter in that repository alone; the team file and
  overlay still name only adapters the plugin ships.
- **`harness-config` (`audit-pass`) moves its team layer.** The Implementers row names the
  `suppressions` mapping of `<home>/harness-config.yaml` as the team layer, with `.claude/audit-pass.md`
  read only while that file is absent, for one release; the surface leaves the later-adoption list.
- **`verification` gains Implementers and root-rule rows.** Its `proof_level` key lives in
  `docs/conventions/verification.yaml` over the plugin's `userConfig`, with a declared deviation:
  the stricter layer wins and the team file is read from the default branch.
- **`bugs` moves its team layer.** Its keys live in `docs/conventions/bugs.yaml` (schema
  `plugins/bugs/schemas/bugs.schema.json`) and its team `## Gotchas` in `docs/conventions/bugs.md`;
  `.claude/bugs.md` is read for one release while the new file is absent. Its later-adoption row
  goes.

- **The layers, the team-layer location and Implementers** state current fact: a per-person
  value lives in `userConfig`; an Implementers row is a dedicated file unless its merge form is
  `convention doc`; the `plugin-quality`, `architecture` and `authoring-formats` root rule resolves
  the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when unset); a surface on the
  convention home writes its `<home>/**/*.local.*` line with its pointer region.
  `contract_version` is unchanged.

## [2.0] - 2026-10-18

Breaking (major bump): the layer set and the precedence change. Documents only; the shared resolver
and the setup writes follow in their own slices, and a surface keeps its current behavior until its
migration (#5906) lands, as a declared deviation.
[ADR 0075](../../adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)
records the decision and supersedes ADR 0061's layers and paths, ADR 0064 Decisions 2, 3 and 8, and
ADR 0015.

- **Four layers, lowest first.** Plugin default, `userConfig`, team `<home>/<concern>.yaml` (and
  `<concern>.md` for prose), personal `<home>/<concern>.local.<ext>`. The user-global file layer
  (`~/.claude/<name>`, and ADR 0061's `~/docs/conventions/`) retires into `userConfig`.
- **The convention home is bound, not fixed.** The pointer region in the existing `AGENTS.md` or
  `CLAUDE.md` binds `<home>` (default `docs/conventions`), created when missing. Three absences are
  separate and only a missing region asks; an optional `declined` line stops a repeat ask.
- **Instruction text beats config, config beats plugin defaults.** Instruction text never loosens a
  policy-floor key.
- **Invalid value.** The reader names the file, key and value and drops that layer: a valid higher
  layer wins, otherwise the default, and a lower layer's value is never used.
- **`Floor direction` column.** The Implementers table gains it as the one source of each surface's
  tightening direction, with the closed values `no-floor`, `team-only`, `lowest-value`,
  `any-layer-wins` and `stricter-value`.
- **One overlay rule and ignore line.** The overlay is `<home>/<concern>.local.<ext>`; setup writes
  `<home>/**/*.local.*` to `.gitignore` in the same step that writes the pointer. A prose overlay
  replaces whole team sections by heading.
- **Resolution algorithm.** Anchors at the git toplevel, takes `--ref` and stdin, and returns "not
  applicable" at a `$HOME`, ancestor-of-`$HOME` or non-repository root.

## [1.6] - 2026-10-04

Additive (minor bump): a new default location for the team layer and the plugin `userConfig` named
as the lowest layer. Existing locations keep working, the precedence among the three file layers
is unchanged, and no surface has to change.

- **YAML plus JSON Schema for structured configuration.** A structured surface's team layer is
  `docs/conventions/<concern>.yaml`, validated by a JSON Schema whose home is the plugin's
  `schemas/` folder (or the convention folder for a cross-plugin concern). ADR 0044's fenced block
  and `.claude/<name>` stay readable until #5906 migrates each surface. The layers table lists
  `userConfig` below the three file layers, and the Expression doctrine names the YAML file as a
  policy floor's dedicated team-layer file.
  [ADR 0064](https://github.com/melodic-software/claude-code-plugins/blob/4126e356ac5fd487f5bd8a425aa63239d8c61e97/docs/adr/0064-home-plugin-customization-in-docs-conventions-yaml.md) records the
  decision.

## [1.5] - 2026-10-01

Additive option (minor bump): a second location for the team layer of a structured surface. The
layer set, the precedence among the three layers, override semantics, and overlay naming are
unchanged, `.claude/<name>` stays a supported location, and no surface has to change.

- **Location axis for the team layer (#5606).** A structured surface's team layer may be the one
  `yaml config` (or `json config`) fenced block in `docs/conventions/<concern>.md`. The docs block
  wins over `.claude/<name>`, which is read when the docs file holds no block, and a resolver
  prints one warning naming both paths when both exist. Two blocks in one file is an invalid
  layer. The Expression doctrine's structured-data bullet points at the axis, and every other
  plugin's `.claude/*` surface is listed for later adoption.
  [ADR 0044](https://github.com/melodic-software/claude-code-plugins/blob/4126e356ac5fd487f5bd8a425aa63239d8c61e97/docs/adr/0044-default-structured-team-config-to-a-docs-convention-file-with-a-claude-fallback.md)
  records the decision. `testing` (`audit`, `test-scan`) is the first adopter and declares a hard
  stop on an unusable layer where rule 5 degrades soft.

## Location outliers ratified, 2026-09-29

- **Consumer config placed outside `.claude/` is declared, not drift (#3577).** `standards`
  (`<standards_dir>/`), `songwriting` (`songwriting/templates/pat-pattison/`) and the `work-items`
  recurring schedule (`.github/recurring-schedule.json`) are recorded as Declared exceptions, each
  with a four-part record, and `songwriting` and the schedule gain Implementers rows.
  ADR 0042 rules on location
  only and names the recursive `.claude/**/*.local.*` line as the canonical overlay spelling,
  applied when each surface next touches its setup. No `contract_version` bump: declaring
  exceptions changes neither precedence nor what a layer means.

## Semantics table generated, 2026-09-29

- **The glance table is generated from the Implementers rows (#3575).** The Implementers table
  gains `Who wins` and `Merge form` columns; `scripts/sync-config-cascade-semantics.py` writes the
  glance table from them and `--check` fails on drift. No `contract_version` bump: a derived view
  and documentation columns, not a rule change.

## Consumer gotchas forms narrowed, 2026-09-29

- **`consumer-gotchas.md` permits one local form (#3547).** Consumer gotchas live in the `## Gotchas`
  section of the plugin's existing cascade file; the dedicated `.claude/<plugin>/gotchas.md` form is
  removed and the plugin-cache rationale corrected. No `contract_version` bump: narrows a sibling doc.

## Consumer gotchas reader wiring, 2026-09-28

- **`bugs` concatenates consumer `## Gotchas` at skill load (#3547).** `/bugs:scan` and
  `/bugs:write` pre-compute `scripts/concat-gotchas.sh` over the three cascade layers, applying
  the 1.3 special-root classification: a home-rooted or non-repository root reads user-global
  only, and a layer path that names the user-global file is not read twice. The
  participating-plugins row in `consumer-gotchas.md` moves from follow-up to wired. No
  `contract_version` bump: plugin reader, not a contract rule change.

## [1.4] - 2026-09-29

Additive relaxation (minor bump): the overlay-naming rule "no plugin writes the consumer's
`.gitignore`" becomes that rule plus two declared consumer-root append exceptions.
Recommend stays the default posture.

- **Overlay naming names its exceptions (#3573).** `/source-control:setup apply` appends the
  recursive `.claude/**/*.local.*` line and `/work-items:setup apply` appends
  `.work-item-tracker.local.json`; each announces the edit and touches nothing else. A
  self-ignoring `.gitignore` inside a plugin-owned directory is a different file, not an
  exception. `source-control`'s append is ratified by
  [ADR 0040](https://github.com/melodic-software/claude-code-plugins/blob/0822bda61a013ea266acc01dcf17922873c18675/docs/adr/0040-ratify-the-source-control-setup-append-of-the-recursive-overlay-gitignore-line.md);
  `work-items`' by ADR 0015.

## [1.3] - 2026-09-28

Additive classification (minor bump): a new resolution step that does not change precedence
among layers that apply, and does not change what a layer means. It classifies the resolved
root before any team or overlay read so a home-rooted session cannot treat the operator's
personal `~/.claude/<surface>` as the team layer.

- **Special-root classification (#4672).** When the resolved root is `$HOME` or an ancestor of
  `$HOME`, or is not inside a git working tree, team and overlay are not applicable: report both
  with that reason and resolve user-global only. Layer paths that physically name one file are
  reported as equal rather than read twice. A shared root resolver, and a ruling that would skip filesystem/drive/temp/cloud-sync
  roots, stay follow-up. `source-control`'s `parse-branch-issue.sh` and setup `check`/`apply`
  implement the home-root rule; other surfaces adopt it or record why not. The degrade-soft
  step is now numbered 5.

## Implementers table, 2026-09-28 (architecture map family)

- **Architecture map skills read the existing surfaces.** Every `/architecture:map-*`
  skill reads `architecture_dir`. `landscape_dialect` stays read by `map-landscape`
  alone. `map-data` reads `diagram_dialect.data`; `map-components`, `map-context`,
  `map-containers`, and `map-deployment` read `diagram_dialect.system`.
  No `contract_version` bump: no layering rule changed. The per-skill decision
  stays in the architecture plugin's `reference/config.md`.

## Deviations and Implementers table, 2026-09-28 (gitignore)

- **gitignore postures declared, not converged (#3573).** Recommend stays the
  default. Two consumer-root appends are sanctioned exceptions (`source-control`
  recursive overlay line; `work-items` ADR 0015 overlay line). Own-ignore-file
  inside a plugin-owned directory is a different file. The postures were declared
  in the Deviations list and the Implementers rows; the no-plugin-writes sentence
  was left unchanged (reworded in 1.4).

## Consumer gotchas tier, 2026-09-28

- **Ratified `consumer-gotchas.md` (#3547).** Documents the concatenating cascade tier for
  consumer-contributed skill gotchas (local config vs upstream issues). No `contract_version` bump:
  additive guidance sibling to the core contract; participating plugins wire readers per plugin.

## Deviations and Implementers table, 2026-09-28

- **Semantics-at-a-glance index (#3575).** A who-wins / merge-form table sits above
  Implementers so an operator can see later-wins, policy-floor inversion,
  `code-tidying`'s no-overlay residual, and `repo-fleet-hygiene`'s reversed
  ladder without reading every conformance cell. Engines stay per-surface.
  No `contract_version` bump: no layering rule changed.
- **`code-metrics` `.claude/code-metrics.yaml` (#3847).** The table gains the surface the plugin already ships: all three layers, per-key override, keys owned by `plugins/code-metrics/reference/config.md`. No contract rule change, so no version bump.
- **`source-control` `branch_issue_pattern` fail-closed stop declared (#4673).** The Declared list
  gains the surface's divergence from the degrade-soft rule (resolution step 5 after #4672): a layer whose
  `## branch_issue_pattern` section exists but yields no usable pattern stops resolution with no
  issue number, because the value feeds a `Closes #N` line and a lower source's number could close
  the wrong issue. The row's conformance cell names the exception. The near-miss-heading stop that
  shipped in #4581 was that divergence already, undeclared. No contract rule change, so no version
  bump.

## Implementers table, 2026-09-08

- **`architecture` and `authoring-formats` C4 dialect surfaces (#3910).** The two rows no longer
  sit as unexplained opposites on mermaid fitness. Each points at the mapping in its owner doc
  (`plugins/architecture/reference/config.md`, `docs/conventions/authoring-formats/README.md`):
  `landscape_dialect` is the landscape `/architecture:map-landscape` emits, and
  `diagram_dialect.system` is the opt-in container view `/planning:design` emits. Defaults and
  allowed values are unchanged. No contract rule change, so no version bump.

## Implementers table, 2026-09-02

- **`ai-briefing` team-only, no local overlay (#3580).** The surface no longer recommends a
  `.claude/ai-briefing/**/*.local.*` gitignore line. The implementers row and declared-deviation
  text now record team-only with no local overlay. Named profile selection is profile selection,
  not a `*.local.*` cascade layer. `sources.md`, optional `audience.md`, and optional
  `brand.json` are profile files in the selected team directory, not personal overlays. No
  contract rule change, so no version bump.

## [1.2] - 2026-09-01

- **Expression doctrine (additive, minor).** A second sanctioned expression form joins the
  dedicated file: team-shared prose configuration is expressed as a natural-language convention
  doc at the consumer's convention home, bound by a single pointer line in a marked machine-owned
  region of the root instruction file (the line is the binding; no binding file). Per-operator-
  keyed, structured, policy-floor, and state surfaces stay files. Defines pointer-line rules
  (the file that owns the discovered marked region is canonical; AGENTS.md wins only when both
  files carry a region; a pure `@AGENTS.md` CLAUDE.md shim is not consulted; duplicate and
  missing-target handling as ask-don't-infer FAILs; branch-scoped binding), root-file shape as
  the downstream repo's call, the WARN-visible dual-read deprecation window, the migrated-surface
  overlay WARN, and the machine-scope exclusion. No layer, precedence, or overlay-naming rule
  changes. Ratified by ADR 0018; the Implementers table gains a per-row expression note that each
  migration PR fills.
- **Overlay spelling drift closed.** Every setup recommends the recursive line; the section now
  records the convergence and the two deliberate exceptions.

## Implementers table, 2026-08-28

- **Two rows cited another plugin's skill internals by path.** The `ai-slop` row resolved its
  cascade "in `skills/audit/scripts/detect.sh`" and assigned key ownership to "the plugin's
  `skills/setup/SKILL.md`"; the `testing` (`run-e2e`) row owned its keys at
  `run-e2e/context/e2e-config.md`. All three are plugin-relative paths that resolve against nothing
  from this file, and five plugin surfaces fetch this README over `raw.githubusercontent.com` at run
  time, where the paths are not on disk at all.
  ADR 0018
  makes the plugin the encapsulation boundary for citation: name the public invocation, never a path
  into another plugin's private tree. The rows now read `/ai-slop:audit`, `/ai-slop:setup`, and
  `/testing:run-e2e`. No contract rule change and no layer, precedence, or override semantics
  change, so no version bump. Found by the whole-repo extract-ssot sweep's encapsulation floor.

## Implementers table, 2026-08-23

- **`work-items` overlay allowlist.** The personal overlay may refine linear and
  gitea `auth_env` alongside the original jira auth identity keys. The
  Implementers-table wording now matches the overlay allowlist so a Linear or Gitea
  user can discover the personal configuration the contract already intended
  (#3132).

## Implementers table, 2026-08-19

- **`ai-slop` row added.** The surface implemented the full three-layer cascade from its first
  release and was never tabled, so the table under-reported a conforming surface rather than an
  open gap. Found by a verifier while checking an unrelated exploration: the plugin registered its
  Wikipedia source with `upstream-drift` but was invisible to this table, the same
  shape-implemented-registration-missed defect in two conventions at once. Records the two
  list keys that replace rather than merge (`vocab_add` / `vocab_remove`), and that no key is
  policy-floor class.

## Implementers table, 2026-08-18

- **`work-items` row (#2941).** Flipped from observed deviation (single-layer, CWD-to-root climb) to
  declared: team + gitignored local overlay at the repo root (ADR 0015), per-key allowlisted overlay
  merge (deny-by-default), deliberately no user-global layer, anchored at the repo root with the climb
  removed. Location precedent: `standards` (layers outside `.claude/`). Includes a declared narrow
  exception to the no-plugin-writes-gitignore rule: the root-level overlay is outside the
  `.claude/**/*.local.*` one-liner, so `/work-items:setup apply` appends its line, announced. No
  contract rule change, so no version bump.

## Renamed, 2026-07-23

Folder + concept renamed `consumer-config-layering` → `config-cascade` (#1188). No contract change:
`contract_version` and every layer/precedence rule are unchanged. This is a name/path rename only,
so no version bump. The former clunky three-noun label is replaced by "cascade" (the established
CSS-cascade term for precedence-ordered resolution with override + ratified inversion). All live
references updated; historical topic docs and CHANGELOGs retain the former name as frozen record.

## Implementers table, 2026-08-12

- **`code-tidying` row (#723).** Recorded the declared deviation: no user-global or `*.local.*`
  overlay; team layer over bundled default, with personal variation limited to lane names the team
  does not track (uncommitted team-path lane file never added to the index). No contract rule change

## [1.1] - 2026-07-20

Additive relaxation (minor bump): ratified a named exception class. Default precedence is unchanged for
every surface; the change carves out one surface class that may invert precedence direction on conflict.

- **Sanctioned exception class: policy-floor precedence inversion.** A surface whose team layer encodes
  a policy floor personal layers may extend or tighten but never weaken may invert precedence so the
  team layer wins a direct conflict, provided personal layers stay add/tighten-only and provenance is
  reported. Such a surface is conformant, not a tolerated deviation. `standards` is the exemplar; ruled
  in #649.

## [1.0] - 2026-07-20

Initial published contract, extracted from the tracked-rich-config section in `docs/migration-playbook.md`
so fleet audits have a Convention registry row to check. No rule changed in the extraction.

- Layer set and precedence: user-global → team → local overlay, resolved in that order.
- Override semantics: additive-preferred; per-key override is sanctioned for scalar and closed-list
  keys and must be declared; wholesale replacement of a base layer is forbidden.
- Overlay naming: `*.local.*`, with one recursive consumer `.gitignore` line covering flat,
  folder-form, and profiled surfaces alike.
- Resolution algorithm, including the repo-root anchoring rule and the per-layer gitignore verdicts.
- Deviations recorded as observed, not ratified.
