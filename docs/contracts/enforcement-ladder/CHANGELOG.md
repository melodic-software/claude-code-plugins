# Changelog for the enforcement-ladder convention

Notable changes to the enforcement ladder (SemVer). Renaming, removing or moving a rung is a major
bump. Adding a rung, a reader's selection rule or a boundary-rule location is a minor bump.
Wording-only clarification is a patch.

## [3.5.1] - 2026-12-13

- Changed: Tier 4 states a guidance rule with the reason it matters, and "A recurring correction"
  adds a missing reason when it strengthens a loaded and ignored rule. No rung, id or rule
  changes.

## [3.5.0] - 2026-11-28

- Added: the guardrail criterion opens with a classify step by the organization's enforceability
  tiers (deterministic, detect-then-judge, reasoning-only); a mixed finding is split into parts and
  each part walks the ladder. A deterministic part is tested against all eight criterion items; a
  part proposed for a model-judged hook is held to item 3. The `/corrections:codify` row picks the
  strongest rung for each part.
- Added: `action-guard` covers a check when the agent's turn ends, over its own output (a `Stop`
  hook). `automated-review` is a reviewer agent, the review bot or a session reviewer, and a
  model-judged hook is its blocking form, held to guardrail criterion item 3; the Tier 4 intro
  carves it out.
- Added: "A recurring correction" says a loaded and ignored rule with no rung above is
  strengthened in place, never duplicated, and reported as "no rung above holds it".
- Changed: Sources point at Lauren Tan's `principle-encode-lessons-in-structure` and Matt Pocock's
  `retro` on their default branches, as background. No rung moves or is renamed.

## [3.4.1] - 2026-11-23

- Changed: "edit time", which the ladder never defined, becomes "locally, at the stage the
  check-placement contract assigns". The static-analysis "runs at" column reads `local stage and
  CI`; the harness-setting and action-guard rows read `each agent action`, and the scaffold row
  `generation`. No rung, id or rule changes.

## [3.4.0] - 2026-11-22

- Changed: the `automated-review` rung writes to the repository's review-criteria index when it
  has one, else a repository-owned `CODING_STANDARDS.md`, else `REVIEW.md`, and skips a file a
  standards-sync bot owns. When every candidate is skipped, it writes nothing locally and reports
  the rule as a proposal for the repository the bot syncs `REVIEW.md` from. No rung moves or is
  renamed.

## [3.3.1] - 2026-11-18

- Changed: the `compiler-setting` row and the last "Where boundary rules live" entry no longer
  name a language's compiler options or an architecture-test library. The row keeps one
  language-neutral example; the entry names the repository's own architecture-test configuration.
  No rung, id or rule changes.

## [3.3.0] - 2026-11-17

- Added: the `formatter` rung, first after `compiler-setting` on the static-analysis tier, for a
  style rule a formatter can enforce. It routes to the `fix-cmd` of the repository's ecosystem
  record, or to the format setting that command reads; its check runs the command and fails when
  the tree changed. A style rule no recorded format command can enforce keeps a linter rung. No
  rung moves or is renamed.

## [3.2.0] - 2026-11-16

- Added: the `/architecture:enforce-boundaries` and `/session-flow:retro` reader rows, the two
  carriers that apply their own selection rule and had no row.
- Added: a skill that places enforcement or an instruction and applies no selection rule of its
  own has no reader row and hands the rung to `/corrections:codify` when that skill is available.
  The readers that use a copy only for the "Where boundary rules live" list and pick no rung are
  named: the `review` plugin's `architecture-guardian` agent, and `/architecture:improve` (the
  `boundaries` and `conventions` lenses) and `/architecture:improve-layout`.

## [3.1.1] - 2026-11-15

- Changed: the Rungs section names the sources of the order: Lauren Tan's talk and principle file
  for the tiers, Simon Brown for a compiler setting above an architecture test. No rung, id or rule
  changes.

## [3.1.0] - 2026-11-15

- Added: rung ids for two static-analysis rows that had none, so a skill can write them into a
  proposal or a `Codifies:` record: `compiler-setting` (the "Compiler or type settings" row) and
  `behavior-test` (the "Tests" row). No rung moves or is renamed.

## [3.0.0] - 2026-11-14

The ladder becomes five tiers: a verification tier joins in third place, between static analysis
and guidance. The reason: the pyramid in Lauren Tan's talk "All Code Is Slop (Except
Mine)" (`docs/upstream/poteto-all-code-is-slop-talk.md`, slides 8 and 10) puts verification third, after
the shape of the code and deterministic checks and before written rules (slide 8); verification,
runtime and formal, checks invariants and whether the agent understood the intent (slide 10).
Tests stay on the static-analysis tier, where the talk puts them among the deterministic checks
(slide 9). Formal verification is opt-in: a repository chooses it for the question at hand.

- Renamed: `semgrep-rule` to `syntax-pattern-rule`, named for the capability rather than the tool.
  `semgrep-rule` stays an accepted alias, with a printed notice, through 3.x and is removed in
  4.0.0.
- Added: Tier 3 Verification with the `runtime-verification` and `formal-verification` (opt-in)
  rungs.
- Moved: Guidance from tier 3 to tier 4 and Human only from tier 4 to tier 5.
- Changed: the `custom-analyzer` and `architecture-test` rungs are defined by capability and no
  longer name a tool.
- Added: the Proportion section (most enforcement on the strongest tiers, least on guidance and
  human review, in words with no target) and the Order of work section (lint first, clean up,
  strengthen verification, then automate).

## [2.1.1] - 2026-11-12

- Clarified: the guardrail criterion's policy-class names an action that cannot be undone, exposes
  a secret, or sends data outside the repository.

## [2.1.0] - 2026-11-01

- Added: the `/corrections:codify` reader row, the strongest rung that can decide a recurring
  mistake given as a description, a findings file or review comments.
- Removed: the `/review:audit-enforceability` and `/session-flow:retro` codify reader rows, and the
  "cheapest" order only the first of them used.

## [2.0.0] - 2026-10-21

The ladder becomes four tiers (codebase, static analysis, guidance, human only), strongest first,
with a "runs at" column on the static-analysis rungs and one "Guardrail criterion" section.

- Renamed: `canonical-helper` to `shared-helper`; `hook` to `action-guard`; `llm-only` to
  `automated-review`.
- Added: `harness-setting`, `scaffold`, `instruction`, `skill`, `human-review`.
- Moved: `shared-helper` from below the linters to tier 1, after `make-impossible`, and it counts
  there only when a lint or check names the helper; `action-guard` now follows `harness-setting`
  and precedes `scaffold` in tier 2; the `CLAUDE.md`, `AGENTS.md` and rules-file routing of the old
  `llm-only` rung is now `instruction`, and project docs are `human-review`.
- Removed as rungs: "Git hook or CI" (a place a check runs, now the "runs at" column) and the
  code-content hook (the same check as a linter rule or a test).
- Unchanged ids: `make-impossible`, `editorconfig-severity`, `analyzer-pack-rule`,
  `custom-analyzer`, `semgrep-rule`, `architecture-test`.
- Added the Guardrail criterion (eight conditions), the forgotten-versus-ignored rule for a
  recurring correction, and the selection rows updated to the new ids.

## [1.0.0] - 2026-10-04

Initial ladder: one strongest-first rung list, from `make-impossible` through compiler settings,
the four analyzer and linter rungs, `canonical-helper`, `architecture-test`, tests, git hook or CI,
`hook` and `llm-only`; the list of places boundary rules live; the selection rules of
`/harness-config:audit-automation-gaps`, `/review:audit-enforceability` and `/session-flow:retro`
codify; reordering through project instructions; and the codebase and its history as the memory.
