# The built-in `/ultrareview` command: decision records

Detail behind the `## Boundary` section in [SKILL.md](../SKILL.md). Each row is our decision and the
upstream section to read live before acting on it.

| Decision | Pointer |
|---|---|
| `/ultrareview` is a multi-agent review in a cloud session, unlike this skill's local panel; read what it runs and where before comparing the two | [ultrareview: how ultrareview compares to /code-review](https://code.claude.com/docs/en/ultrareview#how-ultrareview-compares-to-/code-review) |
| An attended council run ends by suggesting `/code-review ultra`, the documented form of `/ultrareview`; the person decides whether to run it | [ultrareview: run ultrareview from the CLI](https://code.claude.com/docs/en/ultrareview#run-ultrareview-from-the-cli) |
| The suggestion says it draws on the plan's limited ultra runs and states no number or price | [ultrareview: pricing and free runs](https://code.claude.com/docs/en/ultrareview#pricing-and-free-runs) |
| The gate basis is the account and provider requirements; read them before saying the command is out of reach | [code-review: escalate to ultrareview](https://code.claude.com/docs/en/code-review-local#escalate-to-ultrareview) |
| This skill never starts it, and an unattended run only writes the withheld line | [ultrareview: run ultrareview non-interactively](https://code.claude.com/docs/en/ultrareview#run-ultrareview-non-interactively) |
