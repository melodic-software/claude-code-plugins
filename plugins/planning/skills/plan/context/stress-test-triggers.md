# Stress-Test Trigger Criteria

Under `plan_stress_test: auto`, HIGH or CRITICAL plans and explicit stress-test requests go to Step 4 `/planning:devils-advocate` alone. Otherwise, MEDIUM plans, LOW plans with a trigger and explicit plan review requests go to Step 3 `plan-reviewer` alone, subject to SKILL.md's "Reviewer" gate (including the `plan-panel` skip). Other LOW plans skip both. `verification: strict` or `plan_stress_test: both` selects both reviews. See context/create.md Step 3b for overrides.

## Triggers for reviewing a LOW plan

- **Infrastructure changes:** hooks, CI/CD workflows, build configuration, deployment scripts, MCP server config. These affect every session or every build
- **Architecture decisions affecting multiple projects:** new shared libraries, dependency direction changes, layer boundary modifications
- **Cross-cutting concerns:** logging, error handling, observability, authentication. Changes propagate across the codebase
- **New conventions or enforcement mechanisms:** new analyzer/lint rules, new hooks, new agent-instruction rules. These constrain all future work
- **Multi-step implementations with 3+ steps** that touch undocumented or poorly-understood behavior. The failure surface area grows with step count
- **External dependency changes:** adding, removing, or upgrading third-party packages. Especially when the package interacts with other dependencies
- **Security-sensitive changes:** auth, tokens, secrets, permissions, network boundaries
- **Breaking changes:** anything that changes a public API, removes a feature, or modifies behavior that other code depends on

## Not triggers (the blast radius alone decides)

- **Single-file documentation updates**, unless the doc drives enforcement (e.g., agent-instruction rules)
- **Trivial code fixes:** typos, formatting, comment updates
- **Test-only changes:** adding or fixing tests without changing production code
- **Config tweaks with well-understood behavior:** editor-config severity changes, gitignore patterns

## Gray area: use judgment

- **2-3 file changes with clear scope.** If the files are independent, skip. If they interact, treat it as a trigger
- **New skill creation.** Treat it as a trigger if the skill composes other skills or has side effects. Skip for simple reference skills
- **Refactoring without behavior change.** Usually skip, unless the refactoring changes module boundaries

## How to assess blast radius

Ask these questions:

1. **How many files/projects are affected?** 1-2: LOW, 3-10: MEDIUM, 10+: HIGH
2. **Are other developers/sessions affected?** Shared config, hooks, CI: HIGH
3. **Is it reversible?** Git revert works: LOWER. Database migration, published API: HIGHER
4. **Are there automated checks?** Analyzer rules, architecture tests, CI gates reduce risk
5. **Does it touch undocumented behavior?** If yes, treat it as a trigger regardless of scope. Use the routing above

Combine into: LOW / MEDIUM / HIGH / CRITICAL

## Domain-specialist skills for stress-testing

When a trigger or a Step 4 stress-test touches a domain with a dedicated enabled skill or plugin (cloud deployment, AI/ML, edge compute, MCP design), cite that skill's slash invocation for deeper analysis. See [plan-template.md](plan-template.md) "Domain-specialist skills during planning".
