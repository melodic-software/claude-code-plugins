# Evals

Policy for when plugin evals run, which cases run, and how results gate merges. Execution mechanics live in `/evals:plugin-eval`, statistics/grading in `/evals:methodology`, and CI enforcement in `.github/workflows/pr-run-plugin-evals.yml` and `.github/scripts/plugin-eval/`.

## Where and on what

- Required only for: a new case; a grader, prompt, fixture, or scaffold change; or a **cut** (removing/rewording instruction text in `SKILL.md`, reference/action files, or an agent body, including moving text to on-demand files or inserting negating words).
- **Exempt (no run):** edits strictly inside `## Next`, `## Related`, or `## See also`; renaming routing headings; routing-only `description`/`when_to_use` edits; decided-term glossary swaps (`docs/glossary.md`); pure comment-line deletions outside agent-visible eval fixtures; description-only case edits; additive skill edits; swapping restated upstream facts for pointers; and validated renamed-reference repairs (`plugins/evals/skills/plugin-eval/scripts/select-cases.py` is the canonical classifier).
- New skills ship with at least one deterministic triggering case; new gates/stop rules ship with fire and no-fire cases. No scheduled or whole-suite runs.

## Scope, execution, and credentials

- Run **in CI only** (never local API-billed `claude plugin eval`), scoped strictly to affected cases via `/evals:plugin-eval select <diff-base>`. A case's `covers.txt` narrows that selection to cuts in the skill sections it names ([section covers](../../plugins/evals/skills/plugin-eval/reference/select.md#section-covers)); give a new case of a frequently edited skill one. Always pass `case`, `cases`, or `tag` via `workflow_dispatch`, never an unscoped whole suite. Legacy `evals.json` is not evidence; convert or add `case.yaml`.
- State the case list, agent-run count (`cases * runs * arms`), and list-price estimate on the PR before dispatch. Split sets exceeding per-run cost caps across multiple dispatches.
- **Pre-merge vs. post-merge:** Cuts and case changes with deterministic graders run a pre-merge **compare run** (`mode: compare`) whose PASS lets the person who added the eval hold remove it. PRs that cannot compare (new/edited deterministic cases with no skill edit, judge-only cuts, script/scaffold-only edits, skill renames, or compare runs succeeding `Compare Cannot Start: compare-refused|compare-key-stopped|compare-tool-not-granted`) merge once `/evals:validate` passes and immediately run a default-branch `mode: suite` (`runs: 5`) pass; a FAIL below baseline or no-plugin arm reverts the PR unless proven to be a pre-existing main defect or positive partial gain. Such a PR has no compare before-score, and none is made before merge; a FAIL on a grader or judge point in text the PR's diff did not change is fixed forward in a follow-up PR, not reverted.
- Eval workflows read only `EVALS` role secrets (`EVALS_CLAUDE_API_KEY` first, falling back to `EVALS_CLAUDE_CODE_OAUTH_TOKEN` on trusted human PRs or scoped default-branch suites). `CLAUDE_EVALS_DISABLED` stays `false` (owner emergency kill switch only).

## What a case must earn

A case costs `runs * arms` agent runs each time selection picks it, so it stays only while it can catch a regression nothing cheaper catches. Upstream gives starting sizes and no ceiling or retirement rule ([plugin evals](https://code.claude.com/docs/en/plugin-evals), [skill best practices](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices), [evaluating skills](https://agentskills.io/skill-creation/evaluating-skills)); the rules below are this repository's.

- **Keep** a case that is one of: the skill's deterministic triggering case or a near-miss should-not-fire case; one side of a gate; an encoded preference (a repository-specific step, order or format the base model cannot guess); a guard for an observed failure; or a capability case whose with arm beats its without arm.
- **Prune** a case that repeats another case's prompt and outcome (keep one per cluster), restates `SKILL.md` wording in a regex, checks deterministic script behavior (that belongs in the script's test), passes as well without the plugin while guarding no observed failure, or is one cell of a variant matrix built to compare designs (dispatch an experiment by `tag` and delete it when decided). Never prune the last deterministic triggering case of a skill or one side of a gate.
- **Fix, do not prune,** a case whose graders cannot fail, cannot pass correct behavior, or lean on an uncalibrated judge a deterministic grader could replace. A fix changes graders, so it runs in CI as above; when that run is out of scope, record the fix on a tracked issue.
- **Size.** A skill needs a triggering case, a should-not-fire case, both sides of each gate, then one case per distinct edge or observed failure. Past `8` cases a skill needs a reason: the `evals-cases-over-guide` counter in `.performance/ratchets.json` holds each such skill's excess over `8` at its current value, so adding a case past it removes another or raises that skill's ceiling in a reviewed line.
- **History.** A case at `1.00` in both arms across its valid suite runs does not discriminate: retire it unless it is a triggering case, a gate side or a failure guard, whose job is to stay green. A case whose without arm beats its with arm points at the skill, not the case.
- **Ceilings.** The `evals-uncalibrated-judged` and `evals-legacy-sets` counters in `.performance/ratchets.json` hold judged graders without samples and legacy `evals.json` sets at their counts (`plugins/evals/skills/audit/scripts/audit-suite.py --counter`); each count falls as cases are calibrated, converted or pruned.

## Verdict and graders

- **Loss floor:** `2 / min(runs_before, runs_after)` (`0.67` at 3 runs, `0.40` at 5 runs; `<3` runs is `VOID`). A grader with base pass rate below the loss floor cannot show a loss; graders marked `cannot pass with the granted tools` in `results.json` advisories are `VOID` (`.github/scripts/plugin-eval/compare-verdict.mjs`).
- Prefer deterministic tool-call graders. Judged graders count only after calibration against owner-labeled `samples/`; the dispatching session posts judged eval-pair records manually.
- Calibrate in CI with `mode: calibrate` and the `judge-model` to trust, scoped by `case` or `cases`, with `advisory: false` so a judge under 90% fails the run; the job summary and `calibration.txt` carry `calibrate-judge.py score` ([calibrating a judge](../../plugins/evals/skills/plugin-eval/reference/calibrating-a-judge.md)).
- A suite names its calibrated judge in a one-line `<eval_dir>/judge-model` file, which every pull request, post-merge and dispatched run uses; a dispatch's `judge-model` input overrides it.
- Eval cases hold no raw session or product transcripts ([rule](../../.claude/rules/eval-case-transcripts.md)).
