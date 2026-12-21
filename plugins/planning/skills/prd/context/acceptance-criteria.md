# Acceptance-criteria capture

Read this whenever capturing verifiable statements (the Step 4 success-metrics and user-story rows and any acceptance criterion) or finalizing `PRD.md` (including `synthesize` and unattended runs). `<plugin-root>` and `<project-root>` are resolved in `../SKILL.md` "Variables".

Two behaviors apply to this PRD's verifiable statements (the Step 4 success-metrics and user-story rows and any acceptance criterion).

## Coverage prompt. Always on, asked once

While capturing them, ask one question: are they missing an **unwanted-behavior** case (an `IF <trigger>, THEN <response>` criterion) and a **state-driven** case (a `WHILE <state>, <response>` criterion)? One prompt covering both, never a per-criterion interrogation, and **"neither applies" is a valid answer** that closes it for the session. This runs whatever the acceptance-criteria format resolves to, and with no convention file present at all; it is a coverage check, not a format.

## Non-interactive runs skip the ask and say so

The **`synthesize` action skips it**, along with any run that has nobody to answer: a dispatched worker, a forked subagent, a headless invocation, or any caller that declared the run unattended. In every one of those the ask is skipped rather than blocking, and the returned summary states that **unwanted-behavior and state-driven coverage went unexamined**. Record the same line in the PRD's **Open questions** section so it outlives the summary.

The unattended condition is **declared by the caller, never sniffed**: never read an environment variable to decide it; `synthesize` is an explicit argument, which is a declaration.

## EARS tags, when the convention selects them

Resolve `acceptance_criteria_format` per "Resolving `acceptance_criteria_format`" below. Under `free-text`, the default and every degrade, every section is emitted untagged, the same shape as a run with no convention file at all. Under `ears`, each acceptance criterion this run emits carries a bracketed pattern prefix on a plain bullet:

| Tag | Pattern |
| --- | --- |
| `[ubiquitous]` | an always-true requirement, no trigger and no state |
| `[event-driven]` | `WHEN <trigger>, <response>` |
| `[state-driven]` | `WHILE <state>, <response>` |
| `[unwanted-behavior]` | `IF <trigger>, THEN <response>` |
| `[optional-feature]` | `WHERE <feature is included>, <response>` |

```text
- [event-driven] WHEN the upload completes, the manifest is rewritten
- [unwanted-behavior] IF the upload fails, THEN the partial manifest is discarded
```

The five names are exactly `ubiquitous`, `event-driven`, `state-driven`, `unwanted-behavior`, and `optional-feature`. A downstream reader matches the literal name, so a variant spelling (`unwanted_behavior`, `unwanted`, `event`) is an untagged criterion that looks tagged and fails silently.

**Scope.** The nine required sections carry no acceptance-criteria list of their own, and this skill adds none: the **Success metrics** table is a measurement with a threshold and a window, not an EARS pattern, and it stays a table under both formats. Tags attach to acceptance criteria this run writes as plain bullets; the durable home for tagged criteria is the Brief `/planning:interview` locks downstream. This skill owes the coverage question, the exact vocabulary, and the same resolution, so a PRD-then-interview pipeline does not change its answer halfway through.

## Resolving `acceptance_criteria_format`

Follow [`<plugin-root>/context/authoring-formats.md`](../../../context/authoring-formats.md) "Resolution ladder", where `<plugin-root>` and `<project-root>` are rendered in `../SKILL.md` "Variables" (unexpanded or empty means unset). Default and every degrade: `free-text`, untagged criteria, exactly today's shape.
