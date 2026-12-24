# The bundled `simplify` skill: pointer records

Detail behind the boundary section in
[SKILL.md](../SKILL.md#boundary-the-bundled-simplify-skill). Each row states the decision this skill takes about the bundled
surface, and the upstream section to read for the current behavior. The sibling `tidy` skill keeps its own record against
the same surface in
[../../tidy/reference/bundled-simplify.md](../../tidy/reference/bundled-simplify.md), "Decision records".

## Decision records

| Decision | Pointer |
|---|---|
| Treat `simplify` as a bundled skill invoked by its own name, never through an alias | The `/simplify` row in [All commands](https://code.claude.com/docs/en/commands#all-commands) |
| Treat every `simplify` run as a mutating pass, so the Native step's mutation gate applies | The same row |
| Give it one group's file list per run, never a time window or a whole repository. One target may already span many files; what still separates the two skills is the time window, the repository mode, and ecosystem grouping | The same row, for the targets it takes |
| A path passed to this skill stays a `48h` sweep over the path and is never handed to `simplify`: the row says it takes a path target, and no docs section says whether it then reviews recent changes or every file under the path. Re-read it before changing this | The same row, for the targets it takes |
| Send whole-file or whole-path cleanup of AI-written code to this skill's `repo <path>` route, where the residue step runs after the simplifier; never rely on `simplify`'s review to cover residue | The same row, for what its review covers. Re-read it before changing this |
| Check presence every run; a session where it does not resolve is an ordinary session | [Bundled skills](https://code.claude.com/docs/en/skills#bundled-skills), for what turns bundled skills off |
| Keep this skill beside the bundled `/batch`. They meet on repository-wide cleanup, and delivery differs by design: this skill only simplifies existing code and ends a repository run in one pull request or in place | The `/batch` row in [All commands](https://code.claude.com/docs/en/commands#all-commands), for how each unit ends |

## Why the verdict is complementary

Same cleanup job, different scale and discipline. `/simplify` is one pass over one target and
applies its fixes; batch-simplify sweeps a time window, a branch, or the whole repository in
waves, grouped by ecosystem in dependency order, with a deferred-items contract, and
docs-mode factual staleness that the bundled skill does not cover. The description's `prefer it`
clause is the routing half of this record.

## Presence

When the bundled skill resolves, the SKILL.md Native step runs it per group in place of the
simplifier agent, except in `docs` mode, in repo mode, or under `--unattended`; otherwise the
simplifier agent runs the group.

## Extraction record

The first observation is a 2026-08-23 extraction of the 2.1.232 binary, in which the skill
appears as a bundled skill. This record re-verified the registration on the installed 2.1.263
binary by string search and read the commands page, both on 2026-09-11; the pointers above were
re-read live on 2026-10-11 and are the live source for everything this record decides.

Probe observation (ours): a string search of the installed 2.1.263 binary on 2026-09-11 found the
registered description "Review the changed code for reuse, simplification, efficiency, and
altitude cleanups, then apply the fixes. Quality only, it does not hunt for bugs; use /code-review
for that". Recheck when a release changes the registration text.
