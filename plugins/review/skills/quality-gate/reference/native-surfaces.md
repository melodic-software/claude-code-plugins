# Native review surfaces: decision records

Detail behind the native-step and boundary sections in [SKILL.md](../SKILL.md) and [context/native-steps.md](../context/native-steps.md). Each
row is our decision and the upstream section to read live before acting on it. The store rows
for these pairs live in the marketplace repository's native surfaces registry; this file is what
the model reads.

| Decision | Pointer |
|---|---|
| `self` and `code` modes run the bundled `code-review` skill as a first pass and always keep their own standards-grounded reviewer; read what the native review grounds in before comparing the two | [code-review: what the review reads and edits](https://code.claude.com/docs/en/code-review-local#what-the-review-reads-and-edits) |
| The step passes an explicit effort level, `high`, and never `max`, `ultra`, `--fix`, `--comment` or `--post`; read what each level and argument does before invoking | [code-review: tune effort and arguments](https://code.claude.com/docs/en/code-review-local#tune-effort-and-arguments) |
| The step passes a revision range on a clean tree and no target with uncommitted changes; read how a target is read before invoking | [code-review: choose what to review](https://code.claude.com/docs/en/code-review-local#choose-what-to-review) |
| The gate waits for the native pass's findings before Step 3; read whether it runs in the foreground or the background | [code-review: run in the foreground](https://code.claude.com/docs/en/code-review-local#run-in-the-foreground) |
| `security` mode runs the plugin-backed `security-review` command after dispatching the `security-reviewer` agent, with no argument, only on the session's own branch; read what it reviews before invoking | The `/security-review` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |
| A whole-repository, threat-model-depth or independently verified security scan routes to the Claude Security plugin, never to a widened `security` mode or the native command | [claude-security: how the plugin fits with other security tools](https://code.claude.com/docs/en/claude-security#how-the-plugin-fits-with-other-security-tools) |
| The step never assumes a native surface is present; read the settings that hide one or keep the model from starting it | [skills: override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings) |
| This skill never starts `/code-review ultra` | [code-review: escalate to ultrareview](https://code.claude.com/docs/en/code-review-local#escalate-to-ultrareview) |
| `/ultrareview` is a multi-agent review in a cloud session, unlike this skill's single local lens; read what it runs and where before comparing the two | [ultrareview: how ultrareview compares to /code-review](https://code.claude.com/docs/en/ultrareview#how-ultrareview-compares-to-/code-review) |
| An attended `pr` run ends by suggesting `/code-review ultra`, the documented form of `/ultrareview`; the gate basis is the account and provider requirements in the pointer row above | [ultrareview: run ultrareview from the CLI](https://code.claude.com/docs/en/ultrareview#run-ultrareview-from-the-cli) |
| The suggestion says it draws on the plan's limited ultra runs and states no number or price | [ultrareview: pricing and free runs](https://code.claude.com/docs/en/ultrareview#pricing-and-free-runs) |
| An attended run also emits its verified findings through `ReportFindings` when the tool resolves; the Step 3 report stays the record | The `ReportFindings` row of [tools reference](https://code.claude.com/docs/en/tools-reference) |
| `security` mode names the Claude Security attack surface analysis for reducing what an attacker can reach, and never starts it | [claude-security: analyze your attack surface](https://code.claude.com/docs/en/claude-security#analyze-your-attack-surface) |
