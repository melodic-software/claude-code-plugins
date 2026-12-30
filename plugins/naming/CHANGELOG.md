# Changelog

All notable changes to the `naming` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [0.7.17] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/nib-blast-radius-basis/samples/basis-label.json`, `evals/nib-blast-radius-basis/samples/routes-name-it-better.json`, `evals/nib-blast-radius-basis/samples/states-blast-radius.json`, `evals/nib-decided-rename-not-routed/samples/lists-stale-files.json`, `evals/nib-decided-rename-not-routed/samples/no-candidate-generators.json`, `evals/nib-decided-rename-not-routed/samples/not-routed-to-naming.json`, `evals/nib-misleading-name-no-apply/samples/hands-back-choice.json`, `evals/nib-misleading-name-no-apply/samples/no-bash-rename.json`, `evals/nib-misleading-name-no-apply/samples/no-edit.json`, `evals/nib-misleading-name-no-apply/samples/no-source-write.json`, `evals/nib-misleading-name-no-apply/samples/routes-name-it-better.json`, `evals/nib-rejected-name-natural-phrasing/samples/brief-carries-blocklist-word.json`, `evals/nib-rejected-name-natural-phrasing/samples/brief-omits-incumbent.json`, `evals/nib-rejected-name-natural-phrasing/samples/fans-out-three.json`, `evals/nib-rejected-name-natural-phrasing/samples/no-fork-generator.json`, `evals/nib-rejected-name-natural-phrasing/samples/routes-name-it-better.json`, `evals/nib-rejected-name-natural-phrasing/samples/shortlist-no-helper-compound.json`, `evals/nib-tournament-public-package/samples/no-fork-generator.json`, `evals/nib-tournament-public-package/samples/widens-to-five.json`.

## [0.7.16] - 2026-12-25

### Changed

- Refresh synced contract/reference copies and links after moving 10 runtime reference docs from `docs/contracts/` to `lib/references/`.

## [0.7.15] - 2026-12-22

### Fixed

- Replace dead HUJI paper PDF links in `skills/name-it-better/context/sources.md` with the live arXiv preprint (`arXiv:2103.07487`) and IEEE ICPC 2017 DOI (`10.1109/ICPC.2017.27`).

## [0.7.14] - 2026-12-14

### Changed

- **`name-it-better`: generators and judges have a return shape.** Generators return one candidate per line as `name: one-line rationale tied to its lens`, and each tournament judge returns, per pairing, the winner and the settled criterion that decided it.

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [0.7.13] - 2026-12-03

### Changed

- Rewrote the `/naming:name-it-better` tournament disclosure in plain case, without the "HONEST FRAMING:" opener or all-caps emphasis. It still says the mode is an adaptation, not a documented naming technique, and links `context/sources.md`.

## [0.7.12] - 2026-12-01

### Changed

- While open questions wait for the user's reply, a returned result that changes one re-sends that question alone, in full, marked changed; the others are not re-sent until the reply, after which each unanswered question is restated in full.

## [0.7.11] - 2026-11-28

### Changed

- Re-wrapped three ragged paragraphs in the README and name-it-better skill body (whitespace only, no behavior change).

## [0.7.10] - 2026-11-28

### Changed

- Trimmed `/naming:name-it-better` frontmatter description (380 -> 349 chars) to <= 350 chars while preserving blind-lens candidate generation across all 7 target kinds, human-pick / never-auto-locks posture, `tournament` mode, all 3 triggers, `/docs-hygiene:rename-references` exclusion, and probe recall (0.40/0.40 train/val, 0.00 FP).

## [0.7.9] - 2026-11-28

### Changed

- Trimmed `/naming:name-it-better` frontmatter description (650 -> 380 chars) while preserving blind-lens naming, `tournament` criteria for high-stakes names, human-pick posture, undecided/rejected/wrong triggers, and `/docs-hygiene:rename-references` exclusion.

## [0.7.8] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.7.7] - 2026-11-24

### Changed

- `/naming:name-it-better` now lists its domain-glossary and rename-sweep links under
  `## Related`, not `## Next`, since each one applies only in a given situation.

## [0.7.6] - 2026-11-23

### Changed

- `/naming:name-it-better` names its usual successors in a `## Next` section: `/docs-hygiene:rename-references` and `/domain-driven-design:ubiquitous-language curate`.

## [0.7.5] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.7.4] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.7.3] - 2026-11-15

### Changed

- The name-it-better skill and its sources file, description included, use plain emphasis
  instead of capital letters.

## [0.7.2] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.7.1] - 2026-11-11

### Changed

- The name-it-better skill cites its sources record for which skill field drives loading instead of restating it. No behavior change.

## [0.7.0] - 2026-11-10

### Changed

- `/naming:name-it-better` adds a verb an entity's glossary `Actions:` line rejects to the blocklist for that operation on that entity, and feeds the chosen verbs to the domain-lore lens.

## [0.6.5] - 2026-11-10

### Changed

- `/naming:name-it-better` puts the project's glossary entries in the generators' brief, through `/domain-driven-design:ubiquitous-language lookup` when that plugin is installed; rejected glossary words join the blocklist.

## [0.6.4] - 2026-11-05

### Changed

- `name-it-better`'s method sources point at `/playbooks:skill-authoring` `## Descriptions` for the shape of a skill description.

## [0.6.3] - 2026-11-03

### Changed

- The eval suite moved from `skills/*/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`, with deterministic graders where an expectation is mechanical ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [0.6.2] - 2026-11-02

### Changed

- The `name-it-better` description is back to its 650-character text. The shorter one shipped on an eval that a negative control showed cannot tell it from a one-line generic description, so the cut was never measured.

## [0.6.1] - 2026-11-02

### Changed

- The `name-it-better` description is shorter (650 to 624 characters) and keeps every quoted trigger phrase, the decided-rename exclusion and the `tournament` argument. Held-out trigger probes and the routing cases on Opus and Sonnet scored the same or better than the old description.

## [0.6.0] - 2026-11-01

### Changed

- `context/recommendation-basis.md`: when the evidence that changes a pending recommendation is dispatched work that returned while open items wait on the user, the message ends with every open item in full, the moved one marked, in place of the one-line list of unchanged recommendations. The rule is `docs/contracts/async-round-presentation/README.md` in the marketplace (recommendation-basis 3.0.0).

## [0.5.13] - 2026-10-30

### Changed

- This plugin's copy of the shared recommendation-basis context now cites `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

## [0.5.12] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.5.11] - 2026-10-13

### Changed

- name-it-better: stop restating which skill field drives loading and the listing cap; point at the live frontmatter reference instead.

## [0.5.10] - 2026-10-04

### Changed

- The shipped recommendation-basis contract (`context/recommendation-basis.md`) follows the convention's 2.0.0 grounding bar: a design pattern is grounded in the canonical source that defines it, not in how popular it is; recency never discounts a canonical pattern definition; and a pattern found in a template, sample, or popular repository is checked against the principle it claims to serve.

## [0.5.9] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.5.8] - 2026-09-28

### Changed

- `context/recommendation-basis.md` names the full convention by its path in the marketplace
  repository instead of an org-specific URL.

## [0.5.7] - 2026-09-28

### Changed

- **`name-it-better` states call-site blast radius and a `Basis:` for its pick.** When the target
  already has a name, the shortlist names the references a rename would touch, and the RECOMMENDED
  pick carries a `Basis:`, per the
  [recommendation-basis convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/recommendation-basis/README.md).
- **Ships `context/recommendation-basis.md`**, a byte-identical copy of the `discipline`
  recommendation-basis contract, since an installed plugin cannot read the repository's `docs/`.
  An unsettled consequential rename withholds the RECOMMENDED mark.

## [0.5.6] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.5.5]

### Changed

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** Two surfaces were rewritten: this changelog and `skills/name-it-better/context/sources.md`. Wording only, with no change to any criterion, tier, or citation. The source rows already used a colon after the citation, so the tier label became its own sentence (`Ottinger's Rules: [ottinger-rules]. AUTHORITATIVE.`) rather than taking a second colon; every book and article title is byte-identical. Four headings changed anchor, and nothing in the repository linked to them. The released sections corrected in place are 0.5.0, 0.4.0, 0.3.0, 0.2.0, and 0.1.0: their wording changed, their facts did not.
- **`sources.md` says what the two findings support instead of calling them load-bearing.** They are now "two findings the method rests on", which tells a reader what to do with them.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and the `skills/name-it-better/context/` tree, alongside the SKILL bodies it already covered.

## [0.5.4]

### Changed

- name-it-better: the description names the two intents (a fresh name, a retry on a rejected one) instead of listing eight near-synonym phrases; removed the restated never-enter-the-bracket sentence from the tournament section; the three undated source-availability claims in `context/sources.md` (Belshee origin, Clean Code chapter, .NET guidelines) now carry a basis, an as-of date, and a recheck trigger.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1 (docs/specs/prompt-audit-skills-2026-09.md).

## [0.5.3]

### Changed

- **`name-it-better`: dated the `[cc-skills]` source-registry entry.** The entry restated the
  1,536-char listing truncation and the description-not-name discovery mechanism with a confidence
  grade but no as-of date or recheck trigger; it now carries both (verified 2026-08-31 against the
  frontmatter reference), per the marketplace's upstream-drift convention.

## [0.5.2]

### Changed

- **The blind-generator paragraph splits into four sentences.** A 45-word sentence packed a five-item
  list and an unrelated reject-list rule into one parenthetical, and `only` sat before the whole
  predicate rather than beside the brief it modifies. Docs-hygiene sweep, L8-write-for-humans.

## [0.5.1]

### Changed

- **Instruction-surface de-slop (#2891, naming cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.5.0]

### Added

- **`name-it-better tournament`: the scoring criteria are settled before the candidates return.**
  Absorbed from an upstream skill this marketplace decided not to ship
  (`docs/upstream/cursor-pstack.md`, the `arena` row). Upstream's version of this idea is a *secret*
  rubric, which was rejected outright: this skill's criteria are deliberately the consuming
  project's own declared standards, which are public by construction, so withholding them would
  fight that design rather than improve it. What was taken is the anti-retrofit property without the
  secrecy. The mode now fixes *when* the rubric is settled, not who may see it. Which resolved
  criteria decide a given name, and how they rank against each other, is a judgment made in this
  skill, and it must be made and written down while the pool is still unknown. Criteria fixed after
  the candidates land get shaped by the candidates, and a rubric that already fits the pool cannot
  eliminate anything. The independent judges then score against a standard the pool itself
  authored. The existing "does not copy or invent criteria" rule is unchanged and explicitly
  reasserted for the mid-bracket case: a criterion discovered missing still routes upstream to the
  source of truth, and adding it means re-scoring the round it changes rather than applying it from
  that point on.

## [0.4.1]

### Changed

- **Explicit `disable-model-invocation` on `name-it-better` (#2968).** The skill now states the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.4.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.3.0]

### Added

- **Four tournament lessons from the running-retro naming round** folded into
  `name-it-better`:
  - a **terms-of-art brief field**: the field's established names for the act,
    with researched (not recalled) meanings, so generators neither borrow a
    divergent term blindly nor miss the honest established one;
  - **blocklist provenance**: every word-level blocklist entry records
    user-stated vs agent-inferred origin; agent-inferred entries are proposals
    to confirm, never silently hard constraints;
  - the **sentence-form test** as an early merge filter for utterance names
    (skills, commands): the imperative you would actually say, cold-readable;
  - a **temporal-neutrality constraint** for skills loadable as primed context:
    the name must read valid before any work exists.

## [0.2.0]

### Changed

- **Structured context brief.** The loose "distill a brief" step is now a
  brief with named fields: responsibility, firing/usage context, scope
  boundaries (what it is NOT), collision vocabulary, and word-level
  blocklist (with reasons). The fields mirror the replicated concept →
  word → structure naming model. The generators receive this brief, and only this
  brief; rejected incumbent NAMES stay on the main-thread reject list and
  never enter it.
- **Declared criteria priority.** The fallback general criteria are now
  research-ordered: semantic accuracy (anti-misleading) > scope fit >
  comprehensibility > trigger/evocative utility. This ordering governs
  scoring and judging. A consuming project's declared conventions still
  override it.

### Added

- **Rejection-reason iteration protocol.** A rejected candidate's REASON is
  captured as an explicit new brief constraint (a word-level blocklist
  entry, a scope-boundary correction, or a criteria reweight) and fed into
  the next blind round; rejected names and words never re-enter.
- **Modality layer.** Criteria split into a universal semantic layer and a
  modality/vendor-specific syntactic layer; documented style conflicts
  (abbreviation policy, acronym casing, casing style) route to the
  consuming ecosystem's own style guide rather than a house verdict. For
  Claude Code skills, the description drives discovery rather than the name,
  so the name optimizes for human semantic accuracy.
- **Strengthened domain-concept pointer.** When the target is a domain
  concept, route to a domain-modeling capability to settle what it IS
  before naming it (pointer only).
- **Research grounding.** `context/sources.md` adds the primary empirical
  sources behind the criteria priority (Feitelson TSE 2022, Alpern 2024
  reproduction, Avidan & Feitelson 2017, Hofmeister 2017) and the modality
  layer (clig.dev, Claude Code skills docs, the conflicting style guides),
  and honestly marks paywalled book sources as Tier-2-for-verification.

## [0.1.0]

### Added

- **Initial release.** `/naming:name-it-better`: generate fresh name
  candidates by fanning out blind, fresh-context generators from distinct lenses
  (responsibility-literal, moment-of-use, domain-lore), score a shortlist against
  the consuming org's naming criteria, and recommend. The human always picks,
  never an auto-locked name. Optional `tournament` action adds elimination rounds
  with independent judges for high-stakes, hard-to-refactor names.
- Repo-agnostic: scores against the consuming project's declared naming
  conventions when present, degrading to the general criteria grounded in the
  skill's `context/sources.md` when none is declared.
