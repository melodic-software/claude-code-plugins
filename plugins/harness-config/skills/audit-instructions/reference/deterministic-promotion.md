# Deterministic-promotion rubric (`--promote-deterministic`)

Read-only rubric for identifying imperative prose rules in tracked agent instruction files
(`AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `.claude/rules/**`, and consumer-declared instruction files)
that require **zero judgment** and can be promoted into deterministic enforcement, then deleted from
prose.

This rubric does not restate the repository's rung definitions or placement budgets; it applies:

- [Enforcement ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/enforcement-ladder/README.md) (tier order and guardrail criterion),
- [Check placement](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/README.md) (coverage, local hook duration budgets, and CI backstop), and
- `${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md` (discovering the repository's existing linters, formatters, hooks, and CI checks without hardcoded tooling literals).

## Stage 1 input

Run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/instruction-inventory.py" --repo "<target-root>" --promote --json --unattended` (or `--raw-inventory` when inspecting the full discovered check inventory). Never walk gitignored directories.

## Strict zero-judgment gate

Evaluate every imperative rule against one binary question before promoting it:

> **Can a machine decide pass or fail mechanically with zero reasoning, zero domain judgment, and
> under 5% false positives (rubric guideline checked by the eval scenarios)?**

- **FAIL (keep in prose):** Any rule that requires domain context, architectural taste, weighing
  trade-offs, judging clarity/cohesion/maintainability, or choosing among valid designs **stays in
  prose**. Never force a judgment-bearing rule into a brittle regex, linter, or hook.
- **MIXED:** Split a mixed rule into its mechanical part (eligible for promotion) and its judgment
  part (stays in prose), per the enforcement ladder's guardrail criterion.
- **PASS (promote):** Proceed to ordered rung placement below.

## Ordered target-rung placement

Place every passing zero-judgment rule on the **highest viable deterministic rung**, in strict
order (stop at the first rung that can decide the rule without violating check-placement budgets):

1. **Linter, formatter, or static analysis (`linter-formatter-static-analysis`):** native compiler
   option, formatter, `.editorconfig` severity, installed analyzer/linter rule, or syntax-pattern
   rule resolved through `${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`. Runs locally at
   the check-placement stage and in CI.
2. **Git hook plus CI backstop (`git-hook-plus-ci`):** `pre-commit`, `commit-msg`, or `pre-push`
   hook within check-placement's local duration budget, always paired with a CI backstop so every
   human and agent harness is covered.
3. **CI only (`ci-only`):** when the deterministic check exceeds the local git-hook duration budget
   or requires CI-only context.
4. **Harness hook (`harness-hook`) — last resort only:** ONLY when none of rungs 1–3 can intercept
   the rule (for example, blocking a dangerous tool call before execution or guarding an in-session
   agent action that never touches committed files). Every `harness-hook` candidate must state
   explicitly why rungs 1–3 are unviable.

## Prose deletion and read-only contract

- Every promoted candidate **must** name the exact file path and line numbers (`prose_lines_to_delete`)
  to delete from the instruction file once the deterministic check lands.
- The mode is strictly **read-only**: it never edits instruction files, linter configs, or hooks.
- Emit candidates in `candidate-handoff/v1` shape (`dimension: "deterministic-promotion"`,
  `human_gated: true`) validated against `docs/contracts/candidate-handoff/candidate-handoff.schema.json`.
