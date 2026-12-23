# The bundled `simplify` skill: pointer records

Detail behind the boundary section in
[SKILL.md](../SKILL.md#boundary-with-the-bundled-simplify-skill). Each row states the decision this skill takes about the
bundled surface and the upstream section to read for the current behavior. The sibling
`batch-simplify` skill keeps its own
record against the same surface in
[../../batch-simplify/context/bundled-simplify.md](../../batch-simplify/context/bundled-simplify.md), "Decision records".

## Decision records

| Decision | Pointer |
|---|---|
| Treat `simplify` as a bundled skill invoked by its own name, never through an alias | The `/simplify` row in [All commands](https://code.claude.com/docs/en/commands#all-commands) |
| Treat `simplify` as a mutating surface that tidy never invokes or chains into | The same row |
| Route by anchor: `simplify` refines a diff that already exists; tidy hunts a focus area regardless of recent changes | The same row, for the targets it takes; [Review a diff locally](https://code.claude.com/docs/en/code-review-local), for how it relates to `/code-review` |
| Never assume presence; a session where it does not resolve is an ordinary session | [Bundled skills](https://code.claude.com/docs/en/skills#bundled-skills), for what turns bundled skills off |

## Why the verdict is complementary

Both surfaces clean code without changing behavior. They differ in anchor: `/simplify` refines a
diff that exists, and tidy hunts unfiled drift across a glob-scoped focus area regardless of recent
activity, under a scope budget, shipping one structure-only PR. The description's
`Not for current diff (/simplify)` clause is the routing half of this record.

## Presence

Tidy never invokes the bundled skill and never chains into it; a session where it does not
resolve is an ordinary session.

## Extraction record

Probe observation (ours): a string search of the installed 2.1.263 binary on 2026-09-11 found the
registered description "Review the changed code for reuse, simplification, efficiency, and
altitude cleanups, then apply the fixes. Quality only, it does not hunt for bugs; use /code-review
for that", menu line "Clean up the changed code without changing behavior". Recheck when a release
changes the registration text.
