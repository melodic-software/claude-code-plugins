---
bump: minor
---

### Added

- **Behavior-probe cases for permission-rule matching.** A new `rule-matching` area holds paired cases for whole-line matching on a piped line, matching inside a quoted argument, an allow rule against a read outside the working directories, a `$(cat f)` argument, `Read()` denies over `git diff --no-index` and `diff -u` operands (including an absolute `git diff --no-index` operand outside the cwd, in an added working directory, under a `//**/` rule), `Agent(model:*haiku*)` against an alias and a full id, `Read(//**/...)` inside a dot-directory and with a space, and Bash case-sensitivity of a `-r` deny rule. Two `hooks` cases check whether SubagentStart context reaches Agent-tool subagents and Workflow agents. A `transcript-grep` case's optional `requires` lists regexes some transcript line must match, else the case reads `inconclusive`; the Workflow case uses it so a run that ends before a completion notification with an inline result from a finished agent arrives is never read as a fail. They run dry by default; no live run is recorded yet.
