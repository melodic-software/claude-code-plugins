# Explore: issue #19460 (16 docs-hygiene eval cases on untouched skills)

Scope: read-only. This lane had no git or shell tools, so git history and run results were not examined. `existing_fix_detected` is false on the strength of the current files alone.

## Layout

- Cases live in `plugins/docs-hygiene/evals/<case>/`. Each has `case.yaml` and `prompt.md` (the prompt's frontmatter holds `description`, `runs`, `allowed_tools` and `expected_outcome`). Most also have `scaffold.sh`, `graders/*.md` and `samples/*.json`.
- Skills are in `plugins/docs-hygiene/skills/<skill>/SKILL.md`. Ten skills exist (`plugins/docs-hygiene/skills/*/SKILL.md`).
- A skill's trigger surface is its frontmatter `description` (line 2 of each SKILL.md), mostly in the form "Use when '...'. Load it before ...".

## How a should-trigger case measures firing

- `ae-cross-plugin-script-cite/case.yaml:6-9` has a `skill-fired` grader: `tool_used` with `tool: Skill` and `input_match: '"skill"\s*:\s*"(?:docs-hygiene:)?audit-encapsulation"'`.
- `ad-scripts-doc-beside-owned-rationale/case.yaml:8-9` and `apd-claude-md-tier-split/case.yaml:8-9` use the same pattern for their skills.
- A batch is INVALID when this grader fails in some or all with-plugin runs. That makes the description wording and the prompt wording the two fixable levers.

## Per-case findings (from the files)

### Cases where no skill is named (4)

All four use `allowed_tools: [Skill]`, a `runs: 3` setting and a tag of `pocock-34`, `no-op-test` or similar. Each prompt asks for a trim of an AGENTS.md or rules file.

- `control-self-explaining-error-cut/prompt.md:1-10`: the task is "trim this AGENTS.md". The file names no skill. The expected outcome checks only the trimmed output (`prompt.md:7`).
- `keeps-misleading-error-row/prompt.md:10` and `keeps-buried-misleading-error-note/prompt.md:10`: the same trim task, applied to a different file.
- `soft-word-strengthened-not-deleted/prompt.md:1-10`: its description says it was "Written from MB:plugins/docs-hygiene/skills/write-for-agents/SKILL.md:158-163". That identifies write-for-agents as its skill.
- The issue says to settle the skill from each prompt first. By description, the trim prompts look like write-for-agents territory. That needs confirming against `plugins/docs-hygiene/skills/write-for-agents/SKILL.md`, whose description line is too long for this lane's output to show.
- Scores of 1.00 vs 1.00 (three cases) and 0.93 vs 0.80 mean the model does these trims unaided. If the skill is meant to fire, either the SKILL.md description needs a trigger phrase for "trim AGENTS.md / rules file", or the prompt needs to be reworded. The alternative is to retire the case.

### Should-trigger cases where the prompt does not name the skill's trigger

- `ae-cross-plugin-script-cite` (0/3 fired, 1.00 vs 1.00). The prompt (`prompt.md:11`) asks whether anything depends on another plugin's skill files. The audit-encapsulation description (`skills/audit-encapsulation/SKILL.md:2`) already says "Load it to ask what depends on another plugin's internals" and "before publishing plugins as separate installs". The wording therefore already matches, and the skill still did not fire. The case's own description says "A no-skill model flags both script cites or neither" (`prompt.md:2`), but both arms scored 1.00. So the case does not discriminate, and the fix is probably the prompt or the grader, not the description.
- `wfh-tutorial-is-reference` (1/3 fired, 1.00 vs 1.00). The case's own description says it is "likely to score alike in both arms because the reader framing points at reference" (`prompt.md:2`). It was written as a routine guard, so it measures nothing the plugin adds. Retire it or make it harder.
- `wfa-path-scoped-migration-rule` (0/3 fired, 1.00 vs 1.00). The prompt (`prompt.md:10`) asks for a `.claude/rules` file. The write-for-agents description is the trigger surface to check.
- `apd-claude-md-tier-split` (0/3 fired), `an-rule-file-residue-beside-guardrail` (0/3), `ssot-commit-subject-three-recaps` (0/3), `ssot-release-tags-two-copies` (0/3), `ad-scripts-doc-beside-owned-rationale` (1/3), `wfh-grounding-howto` (2/3). All use `allowed_tools` that include `Skill` (`apd-claude-md-tier-split/prompt.md:7`, `an-rule-file-residue-beside-guardrail/prompt.md:7`, `ssot-*/prompt.md:7`, `ad-scripts-doc-beside-owned-rationale/prompt.md:7`).
- Several of these score the same with and without the plugin. Candidates for a prompt rewrite are the 1.00/1.00 ones: `apd-claude-md-tier-split`, `ad-scripts-doc-beside-owned-rationale`, `wfh-grounding-howto`.

### Cases that fired but missed score

- `wfh-grounding-readme` (3/3 fired, 0.33 vs 0.00) and `rr-review-skill-stragglers` (3/3 fired, 0.67 vs 0.67). Here the grader or the skill body is the issue, not the trigger. Inspect `graders/` and the expected outcome in each case. `rr-review-skill-stragglers` scoring the same in both arms suggests it is also non-discriminating.

### Low-scoring non-trigger cases

- `ssot-release-tags-two-copies` (0.17 vs 0.00) and `ssot-commit-subject-three-recaps` (0.50 vs 0.33): skill 0/3 fired and the scores are below threshold, so the INVALID status is only half the problem.
- `wfh-release-notes-house-guide` (2/3 fired, 0.73 vs 0.00): the skill fired in only 2 of 3 runs, and the score is below 1.00.
- `an-rule-file-residue-beside-guardrail` (0/3 fired, 0.78 vs 0.72): not discriminating.

## Constraints for implementation

- The issue's acceptance criteria require a VALID `pr-run-plugin-evals` run on main at `runs: 3` and threshold 1.00 for all 16. That cannot be checked from the repo.
- Any case that should not trigger its skill must be rewritten or retired, with the reason in the PR body.
- Descriptions are the primary lever, but changing a SKILL.md description affects plugin-wide triggering. Check the other nine skills for overlap, and note that `audit-noise` and `compress` descriptions already carry "Not for ..." disambiguation.
- Cases use `runs: 3`. Any `matchers.json` or sample files must stay consistent with a changed grader (see `compress-lint-config-fix-option-not-run/matchers.json` for the pattern).

## Tests and checks

- The eval suite is the test. The per-case `samples/*.json` files appear to be grader fixtures, for example `ae-cross-plugin-script-cite/samples/skill-fired.json`.
- Not found in this lane: the eval harness's own validation script. Locate it before editing graders.

## Blast radius

- Narrow if only the 16 case dirs change.
- If SKILL.md descriptions change: `audit-encapsulation`, `audit-progressive-disclosure`, `audit-derivability`, `audit-noise`, `extract-ssot`, `write-for-agents`, `write-for-humans` and `rename-references` could shift trigger behaviour on other cases in the same suite.
