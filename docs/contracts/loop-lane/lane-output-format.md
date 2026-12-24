# Lane output format

The **lane output format** is the shared shape for what a lane posts: a concise human summary plus a machine-readable `lane-outcome` JSON line where supported ([`.github/scripts/lib/lane-outcome.mjs` L1](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/.github/scripts/lib/lane-outcome.mjs#L1)), defined by [`ci-workflows` `docs/lane-outcome.md`](https://github.com/melodic-software/ci-workflows/blob/main/docs/lane-outcome.md).

Posting rules and overlap protections live in [`posting-lanes.md`](../../../lib/references/loop-lane/posting-lanes.md).

## Adoption

A lane adopts this format when its posting code next changes. Reviewers enforce it on changed posting paths via [`docs/review/README.md`](../../review/README.md) and leave untouched paths unchanged.

## The shared shape

Every surface uses the same order:

1. **Heading**: `<lane> / <activity>`, matching the check run name.
2. **Verdict line**: verb-first outcome (`Passed: no findings.`, `Stopped: usage limit, resets at 14:00 UTC.`, `Fixed: 2 failing tests, pushed abc1234.`).
3. **Bullets**: up to five one-line actionable items; put longer lists behind a run link or collapsed `<details>`.
4. **Record**: the `lane-outcome` line, after the human part or in the dedicated field.

Human-text rules across all surfaces:

- State results and meaning, not step-by-step narration.
- Print the verdict once per surface.
- Stay public-safe (no secrets, token prefixes, emails, hostnames or machine paths; [public safety](https://github.com/melodic-software/ci-workflows/blob/main/docs/lane-outcome.md#public-safety)).
- Use plain American English and no emoji.

## Surface specifications

Per-surface limits and placement live in [`lane-output-surfaces.md`](../../../lib/references/loop-lane/lane-output-surfaces.md):

- [PR comment](../../../lib/references/loop-lane/lane-output-surfaces.md#pr-comment)
- [Check run](../../../lib/references/loop-lane/lane-output-surfaces.md#check-run)
- [Step summary](../../../lib/references/loop-lane/lane-output-surfaces.md#step-summary)
- [Live step log](../../../lib/references/loop-lane/lane-output-surfaces.md#live-step-log)
