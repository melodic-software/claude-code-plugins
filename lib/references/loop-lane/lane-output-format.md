# Lane output format

The **lane output format** is the shared shape for what a lane posts: a concise human summary plus a machine-readable `lane-outcome` JSON line where supported ([`.github/scripts/lib/lane-outcome.mjs` L1](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/scripts/lib/lane-outcome.mjs#L1)), defined by [`ci-workflows` `schemas/lane-outcome.v1.schema.json`](https://github.com/melodic-software/ci-workflows/blob/main/schemas/lane-outcome.v1.schema.json).

Posting rules and overlap protections live in [`posting-lanes.md`](posting-lanes.md).

## Adoption

A lane adopts this format when its posting code next changes. Reviewers enforce it on changed posting paths via [`docs/review/README.md`](../../../docs/review/README.md) and leave untouched paths unchanged.

## The shared shape

Every surface uses the same order:

1. **Heading**: `<lane> / <activity>`, matching the check run name.
2. **Verdict line**: verb-first outcome (`Passed: no findings.`, `Stopped: usage limit, resets at 14:00 UTC.`, `Fixed: 2 failing tests, pushed abc1234.`).
3. **Bullets**: up to five one-line actionable items; put longer lists behind a run link or collapsed `<details>`.
4. **Record**: the `lane-outcome` line, after the human part or in the dedicated field.

Human-text rules across all surfaces:

- State results and meaning, not step-by-step narration.
- Print the verdict once per surface.
- Stay public-safe (no secrets, token prefixes, emails, hostnames or machine paths; [public safety](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0011-record-lane-outcomes-on-check-runs-with-public-safe-fields.md)).
- Use plain American English and no emoji.

## Surface specifications

Per-surface limits and placement live in [`lane-output-surfaces.md`](lane-output-surfaces.md):

- [PR comment](lane-output-surfaces.md#pr-comment)
- [Check run](lane-output-surfaces.md#check-run)
- [Step summary](lane-output-surfaces.md#step-summary)
- [Live step log](lane-output-surfaces.md#live-step-log)

## Named readers

Read by loop-lane skills (`plugins/harness-ops`, `plugins/work-items`) and `lib/references/loop-lane/lane-output-surfaces.md`.
