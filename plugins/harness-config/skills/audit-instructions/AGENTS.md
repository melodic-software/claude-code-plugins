# audit-instructions skill: contributor conventions

Local coverage of rows in [`reference/criteria.md`](reference/criteria.md), measured against this
repository's own corpus. Each is an as-of measurement, not a passed check, and changes no Detect,
Remediate, Must NOT flag or Source line.

## I17: second arm

Measured 2026-08-04: zero operative instances in the repository that authored it. The disable
literal occurs six times across four files: three in the catalog, once in the Opus 5
model-adaptation chapter, twice in changelog entries. Every one is a document *about* the
restriction, which is the row's audience-test fence rather than a passed check. **Re-measure
when** a surface here begins prescribing a thinking-disable instead of describing one.

## I17-b: thinking half

Measured 2026-08-04: zero operative instances here. The session-toggle and `budget_tokens`
literals appear only in the catalog, in two model-adaptation chapters, and in changelog entries,
which are descriptions, not prescriptions. **Re-measure when** a surface here prescribes a
mid-session thinking toggle or `budget_tokens` change.

## I18: base row

Measured 2026-08-02: zero instances of all three shapes in the repository that authored this row,
which ships it consumer-facing and unexercised by its own corpus. **Re-measure when** a
round-trip or transcript-replay path lands here.

## I18-a

Measured 2026-08-04: zero operative instances here, on the same footing as the base row, since
nothing in this repository assembles, rewrites, or replays history back to the model. The one
transcript consumer, `session-flow`'s retro parser, selects blocks by testing each item's own
`type` rather than by position, so it is correct by construction rather than by this rule.
**Re-measure when** a history-assembly or replay path lands here.
