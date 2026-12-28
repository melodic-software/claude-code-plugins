# Native review steps and boundaries

Procedural detail for the native review passes (`code-review`, `security-review`) and native review surface boundaries routed from [SKILL.md](../SKILL.md). Substitute `<plugin-root>` per SKILL.md "Spoke paths".

## Native step: code-review (bundled skill)

In `self` and `code` modes, the mode's own standards-grounded reviewer runs alone by default to
avoid duplicating a same-vendor review of the same diff. Only when the user explicitly opts into
an extra native pass and the bundled `code-review` skill resolves in this session does Step 2
invoke it before the mode's own reviewer runs, then fold its findings into the same report. We
never let it replace that reviewer, which grounds in the project's standards, and
this skill's report-only contract and severity vocabulary still apply. One call per run, with an
explicit effort level (`high`), never `max` or `ultra`, and never `--fix`, `--comment` or `--post`.
Target: on a clean tree, the revision range `<review diff base>..HEAD`; with uncommitted changes,
no target, and the result block says so. Before invoking, read the pointers in
[../reference/native-surfaces.md](../reference/native-surfaces.md) for what the skill reviews, which
arguments edit or post, and how a target and an effort level are read.

**Identity check.** The name is in the skill listing; the description is advisory. A description
that reads as a different surface is a likely user or project shadow: skip with a warning. A name
listed with no description is invoked with the warning "identity confirmed by name alone".

**Findings.** The native pass may finish in the background; wait for its findings before Step 3.
Verify each against the diff like any delegated finding, merge duplicates with the reviewer's, and
mark the survivors `native` in the Category column. A finding the reviewer also raised keeps the
reviewer's severity.

**Skip report.** When the user opted into the native pass and the step does not run, the state names why: `did not resolve in this
session`, invocation refused (the reason, never retried), identity mismatch, or a phase-boundary
input (`--worktree`, `--base`, `--report-only`): we run the native pass only on the session's own
branch. When the user did not opt in (the default), skip the native pass and omit the result block, matching [SKILL.md](../SKILL.md).

**Result block.** When the user opted in, the Step 3 report opens with this block:

```text
Native step: code-review
State: ran | did not resolve in this session | invocation refused (<reason>) | identity mismatch | skipped (phase-boundary input | unattended | mode)
Target: <range> | default scope (uncommitted changes) | none
Findings kept: <n> of <m>
```

Under `--unattended`, never invoke `code-review`. If the user opted in, record
`State: skipped (unattended)`. Otherwise omit the result block.

## Native step: security-review (plugin-backed built-in)

In `security` mode, `security-reviewer` runs alone by default to avoid duplicating a same-vendor
security review over the same branch. Only when the user explicitly opts into an extra native pass
and the plugin-backed `security-review` command resolves in this session does Step 2 run it after
dispatching the `security-reviewer` agent as [security.md](security.md) says,
then fold both into one report. Dispatch the
agent before invoking the command: the command's instructions ask for a report of its own, and
that report is only input to Step 3, never the final reply. We pass it no argument, and the step
is skipped under any phase-boundary input; before
invoking, read its pointer in [../reference/native-surfaces.md](../reference/native-surfaces.md) for
what it reviews.
The identity check, the findings handling, the skip report and `--unattended` are those of the
`code-review` step above; the result block reads `Native step: security-review`, with
`Target: current branch` or `none`. A whole-repository or threat-model-depth scan is not this
step's job: [security.md](security.md) "Deep-scan escalation" routes it to
`/claude-security:claude-security` (if enabled).

## Boundary, the bundled `code-review` skill and the plugin-backed `security-review` command

Two native Claude Code surfaces review the same change as `code`, `self` and `security` modes:

- **`code-review` (bundled skill)**: a native review of a diff; what it reads and which arguments
  edit or post are in the pointer records.
- **`security-review` (plugin-backed built-in)**: a native security review; what it reviews is in
  the pointer records.
- **This skill (marketplace plugin).** One lens per run, grounded in the project's standards, the
  organization's `REVIEW.md` and subscribed standards layers, report-only, with verified findings
  in one severity vocabulary.

**Routing.** By default, this skill runs its own standards-grounded reviewer alone (`review:code-reviewer` or `review:security-reviewer`). When the user explicitly opts into the native pass and the surface resolves in this session, the matching Native step runs alongside it (`code-review` before the reviewer, `security-review` after `security-reviewer`). A request for a review with no project grounding
and no gate report can go to `/code-review` or `/security-review` directly. A whole-repository
security scan goes to `/claude-security:claude-security` (if enabled).

**Mutation gate.** We pass `code-review` an effort level and a target only, never `--fix`,
`--comment` or `--post`, and `security-review` nothing; before invoking, read the pointer records
for which arguments edit or post. A person who wants an edit or a posted review runs `/code-review`
themselves.

**Availability is never assumed.** This section states what to do when a native surface resolves,
never that it is present. The pointer records live in
[../reference/native-surfaces.md](../reference/native-surfaces.md).

## Boundary, `/ultrareview`, `ReportFindings` and `claude-security`

- **`/ultrareview` (built-in command)**: a deeper bug review of the branch, run by the person as
  `/code-review ultra`; records in [../reference/native-surfaces.md](../reference/native-surfaces.md).
- **`ReportFindings` (built-in tool)**: renders a typed findings list in the host UI; Step 3 in
  [SKILL.md](../SKILL.md) says when the gate calls it.
- **`claude-security` (marketplace plugin)**: its attack surface analysis proposes changes that
  shrink what an attacker can reach; [security.md](security.md) names it.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The team `docs/conventions/review.yaml` value, read by `<plugin-root>/skills/setup/scripts/setup-apply.mjs --check` as [config.md](../../../reference/config.md) "Resolution" says.
2. The user's option, rendered in SKILL.md "Boundary, native review surfaces" as `${user_config.native_suggestions}` (this file arrives unrendered, so take the value from SKILL.md; a literal unexpanded token means unset).
3. None set: `on`.

If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the sentence below and write nothing in its place, not even a note that it was skipped or why.

**Routing.** In `pr` mode: If /ultrareview is available in your session (gate basis: account and
provider requirements in [../reference/native-surfaces.md](../reference/native-surfaces.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../../README.md#configuration)), run `/code-review ultra` for a deeper bug review of this branch; it draws on the
plan's limited ultra runs ([ultrareview: pricing and free runs](https://code.claude.com/docs/en/ultrareview#pricing-and-free-runs)).
Under `--unattended`, with native suggestions on, write `Withheld suggestion (unattended): /ultrareview` instead and do not ask.

**Mutation gate.** This skill never starts `/code-review ultra`, `/ultrareview` or a Claude
Security job; only the person's own run does.
