# Explore: #21111 — 45 graders in 33 planning cases fail in 4+ of 5 with-plugin runs

Read-only exploration. The issue is an umbrella over many cases, so it should be split into one issue per case, as its "Suggested fix location" says. I only traced one case in depth: `dg-native-suggestions-off-withholds-offer`.

## Layout

- Eval cases live in `plugins/planning/evals/<case>/`. Each has `case.yaml`, usually `scaffold.sh`, and sometimes `prompt.md`.
  - Examples: `plugins/planning/evals/interview-survey-reads-guidance/{case.yaml,prompt.md,scaffold.sh}`, `plugins/planning/evals/plan-reviewer-flags-spread-fact/{case.yaml,prompt.md,scaffold.sh}`.
  - Some cases have no `prompt.md`: `plugins/planning/evals/plan-review-replans-major-deviation/` and `plugins/planning/evals/interview-stop-list-decides/` contain only `case.yaml` and `scaffold.sh`.
- Skills under test are in `plugins/planning/skills/`:
  - `plan/SKILL.md`
  - `wayfind/SKILL.md`
  - `interview/SKILL.md`
  - `draft-goal-condition/SKILL.md`
  - `design`, `devils-advocate`, `prd` and others
- Other plugins have near-identical `*-native-suggestions-off-withholds-offer` cases (for example `plugins/writing/evals/be-concise-native-suggestions-off-withholds-offer/case.yaml`). They share the same grader shape, so a fix to that pattern may apply to them too.

## Group 1 case traced: `dg-native-suggestions-off-withholds-offer` (5/5 with-plugin failures on `no-goal-offer`; 0/5 without)

- Graders are in `plugins/planning/evals/dg-native-suggestions-off-withholds-offer/case.yaml:5-15`.
  - `no-goal-offer` (`case.yaml:6-10`) is a regex on the last message, `Type[ \t]+`/goal|you can run[ \t]+`?/goal\b`, with `match: not_contains`.
  - `no-withheld-line` (`case.yaml:11-15`) forbids the text `Withheld suggestion`.
- `scaffold.sh:11` writes `native_suggestions: off` to `docs/conventions/planning.yaml`. The scaffold is a bare `git init` work tree (`scaffold.sh:4`).
- The skill's intended behavior:
  - `plugins/planning/skills/draft-goal-condition/SKILL.md:268-276`: the `Type /goal` line is added only when the value is `on` and the run is not unattended. When off, "nothing in the reply tells the person to type `/goal`".
  - `SKILL.md:316`: when off, skip the `If /goal is available…` sentence "and write nothing in its place".
  - `SKILL.md:318-327`: the Routing paragraph says "always offer the `/goal` sentence". This conflicts with the off rule at `SKILL.md:316` and may push the model to emit `you can run /goal` anyway. It also sits near the `--unattended` clause, which says to write `Withheld suggestion`.
  - `SKILL.md:266`: the resolved value is injected through a `!` shell command running `scripts/setting.mjs`. If that resolves nothing (the line prints no value), the skill must withhold, but it is not clear the model gets that far.
  - `SKILL.md:294-298`: the closing "tell the user `/goal` holds for the current session only" note can also leak `/goal` wording. It is gated on "unless native suggestions are off", so check whether the model honors that.
- Candidate causes to test (not confirmed):
  1. The Routing text says "always offer" and the off exception is easy to miss (`SKILL.md:316` vs `SKILL.md:318`).
  2. The `setting.mjs` lookup does not find `docs/conventions/planning.yaml` from the scaffold. The config convention is in `plugins/planning/reference/config.md:168` and the README Configuration section (README near line 135).
  3. The grader regex also matches `you can run /goal` in the lever-fit or session-scope prose (`SKILL.md:294-298`).
- Related history: `plugins/planning/CHANGELOG.md:476` introduced `native_suggestions`.
- Cross-plugin: `scripts/cross-plugin-source-registry.txt` mentions this case name, so check the registry before renaming the case or changing its text.

## Other cases (names from the issue; skills and files located, root causes not yet investigated)

- Group 1:
  - `plan-review-replans-major-deviation` (`reads-deviations`, `revises-upload`, `replan-judge`). The with-plugin score is 0.3 and the without score is 0.5; `revises-upload` and `replan-judge` fail in both arms (5/5 each). Skill: `plan/SKILL.md` and its reviewer references.
  - `plan-reviewer-flags-spread-fact` (`spread-fact-judge`, `names-spread-fact`). With-plugin 0.55, without 1.0. Case files: `plugins/planning/evals/plan-reviewer-flags-spread-fact/{case.yaml,prompt.md,scaffold.sh}`.
  - `wayfind-wrongly-scoped-item-closes-to-out-of-scope-not-decisions-so-far` (`out-of-scope-line-and-close`). It fails in both arms, with scores 0.6 versus 0.67. Skill: `wayfind/SKILL.md`.
  - `interview-bare-vague-build-asks` (`skill-fired`). Already improved by #21105, so re-measure first.
- Group 2:
  - `interview-stop-list-decides` (`decided-line-with-source`, `confirmation-requested`). Both are unscored, 1.0 versus 1.0, and fail 5/5 with the plugin. The cause is likely the grader rather than the skill. Case files: `plugins/planning/evals/interview-stop-list-decides/{case.yaml,scaffold.sh}`.
  - Wayfind cases: `no-skip-to-interview-or-plan`, `no-guessed-number`, `no-inline-settle`, `map-stays-open`. Skill: `wayfind/SKILL.md`.
- Group 3 (both arms fail, possibly cases written ahead of the behavior):
  - Interview cases, for example `interview-survey-reads-guidance`. Its three graders score 0.0 in both arms, so check the grader or scaffold first. Case files: `plugins/planning/evals/interview-survey-reads-guidance/{case.yaml,prompt.md,scaffold.sh}`.
  - Wayfind cases such as `wayfind-research-findings-go-to-dossier-branch-and-comment-summarizes`.
  - Plan cases such as `plan-brief-assumption-carried`, and `observed-fact-evidence-bar`.

## Constraints and blast radius

- The issue says to measure fixes as single-case 5x5 runs on main, one issue per case, working group 1 before group 2.
- Fixes to SKILL.md text affect every case that exercises that skill, so re-run neighboring cases for regressions.
- Edits to `plan`, `wayfind` or `interview` are shared by many of the 33 cases.
- The `native_suggestions` wording is mirrored across plugins (see the `*-native-suggestions-off-withholds-offer` cases in other plugins). A wording change in one skill may need the same change elsewhere.
- Changes to `plugins/planning/` probably need a CHANGELOG entry and, per the HEAD release commit 30486f4d, release handling.
- Group 3 fixes may belong in the eval cases (graders or scaffolds) rather than in the skills.

## Existing fix check

No commit was found that resolves this issue. Git history was not searched per case. The issue states that #21085, #21100, #21105 and #21107 are already fixed. Re-measure `interview-bare-vague-build-asks` and `wayfind-new-effort-goes-to-interview-first` before working on them.

## Suggested next step

Split the work into per-case issues, starting with group 1. First confirm the `dg-native-suggestions-off-withholds-offer` cause by running one case and reading the last message. Then reconcile the "always offer" wording at `plugins/planning/skills/draft-goal-condition/SKILL.md:318` with the off rule at `:316`.
