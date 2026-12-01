# Native review surfaces: decision records

Detail behind the `## Native step` and `## Boundary` sections in [SKILL.md](../SKILL.md). Each
row is our decision and the upstream section to read live before relying on it. The store rows
for these pairs live in the marketplace repository's native surfaces registry; this file is what
the model reads.

| Decision | Pointer |
|---|---|
| `self` and `code` modes run the bundled `code-review` skill as a first pass and keep their own reviewer; the native pass grounds in `CLAUDE.md`, not in `REVIEW.md` or the standards index, so it never stands in for the reviewer | [code-review: what the review reads and edits](https://code.claude.com/docs/en/code-review-local#what-the-review-reads-and-edits) |
| The step passes an explicit effort level and never `max`, `ultra`, `--fix`, `--comment` or `--post`; which level reaches how far, and how a typed level is remembered, are read live | [code-review: tune effort and arguments](https://code.claude.com/docs/en/code-review-local#tune-effort-and-arguments) |
| The step passes a revision range on a clean tree and no target when uncommitted changes exist; the target forms and the no-target default are read live | [code-review: choose what to review](https://code.claude.com/docs/en/code-review-local#choose-what-to-review) |
| The native pass may run in the background; the gate waits for its findings before Step 3 | [code-review: run in the foreground](https://code.claude.com/docs/en/code-review-local#run-in-the-foreground) |
| `security` mode runs the plugin-backed `security-review` command as a first pass over the session's own branch; it takes no target, so the step is skipped whenever the review diff is not the session's branch | The `/security-review` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |
| A whole-repository, threat-model-depth or independently verified security scan routes to the Claude Security plugin, never to a widened `security` mode or to the native command | [claude-security: how the plugin fits with other security tools](https://code.claude.com/docs/en/claude-security#how-the-plugin-fits-with-other-security-tools) |
| Whether a bundled skill resolves, and the settings that hide it or keep the model from starting it, are read live; the step never assumes presence | [skills: override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings) |
| `/code-review ultra` is a person's cloud review; this skill never starts it | [code-review: escalate to ultrareview](https://code.claude.com/docs/en/code-review-local#escalate-to-ultrareview) |
