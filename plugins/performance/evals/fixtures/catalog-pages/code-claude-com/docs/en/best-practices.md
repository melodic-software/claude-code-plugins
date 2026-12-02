# Fixture page for https://code.claude.com/docs/en/best-practices#steer-the-session, https://code.claude.com/docs/en/best-practices#give-claude-a-check-to-run, https://code.claude.com/docs/en/best-practices#keep-cost-and-context-down, https://code.claude.com/docs/en/best-practices#review-against-your-spec, https://code.claude.com/docs/en/best-practices#run-sessions-in-parallel, https://code.claude.com/docs/en/best-practices#limit-access-with-permission-rules-and-the-sandbox, https://code.claude.com/docs/en/best-practices#keep-claude-md-short, https://code.claude.com/docs/en/best-practices

- After repeated failed corrections, clear and restart with a sharper prompt that carries what was learned
- Give the agent the project's tests, build and lint locally and gate its stop on them (prompt, /goal, Stop hook)
- Clear between unrelated tasks, scope investigations, push exploration into subagents
- Ask the reviewer to flag only correctness and requirement gaps; treat the rest as optional
- Put the check in the prompt, use /goal for a session condition or a Stop hook for a hard gate, and ask for evidence rather than assertions
- Parallel sessions in worktrees, or background subagents, for independent work
- Allowlist trusted commands or use auto mode; flag-only, because it loosens a guard
- Prune each line that would not cause a mistake if removed; move workflow detail to on-demand skills; move must-hold rules to hooks
- Review instructions when things go wrong and test each edit by watching behavior
- Subagents for reading-heavy work; `/clear` between tasks
- Allowlist that specific safe command: flag-only
- Run the change-affected or named tests in the loop and the full suite once before the PR, with the backstops the full-suite-every-change and reduced-gate-no-backstop rows name; no source sets an agent-loop time budget, so any target is this repository's own and labeled so; the best-practices page's example CLAUDE.md prefers single tests over the whole suite, an example file's line, not a measured rule
