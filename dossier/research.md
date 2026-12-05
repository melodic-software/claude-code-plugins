# Research: issue #21115 (harness-ops changelog v2.1.336, 7 handoff items)

## Scope and limits

This lane was read-only and shallow. I examined `reader-contract.md` and `scripts/check-plugin-manifest-presence.sh` and ran a few greps. I did not verify the other items against the upstream docs. The schema file `packages/factory-core/src/slices/dossier/dossier-research.schema.json` was not in the checkout. I followed the output schema supplied with the run instead.

## Findings per item

| # | File | Handoff | Finding |
|---|------|---------|---------|
| 20971 | `plugins/context-usage/reference/reader-contract.md` | correct (unverified) | Lines 184-188 say the module computes `used_percentage` itself, as `total_input_tokens` over `auto_compact_window`. Lines 204-215 say the status line changed basis in 2.1.336 and give a recheck trigger. The block is dated "As of 2026-12-04, Claude Code 2.1.337". `plugins/context-usage/CHANGELOG.md:20` agrees. The claim appears consistent with the tree. A verifier still has to compare it with the live docs at `https://code.claude.com/docs/en/statusline#context-window-fields`. |
| 20972 | `plugins/plugin-quality/scripts/context-zone.sh` | correct (unverified) | A grep for `used_percentage`, `auto.compact` and `2.1.33` in this file returned no matches. The row may be stale or may refer to different logic. Re-read the script before deciding. |
| 20973 | `plugins/harness-ops/skills/audit-performance/reference/known-performance-issues.md` | correct (unverified) | The file mentions 2.1.336 three times. The "true half" rests only on the changelog. Check it against a docs page or a probe. Not examined further. |
| 20974 | `docs/upstream/platform-claude-com-prompting-claude-fable-5-2.md` | correct (unverified) | Not examined. The "true half" needs a docs citation. |
| 20975 | `plugins/evals/skills/plugin-eval/SKILL.md` | adopt | Adoption is an owner decision. The docs do not document the variable. Defer until a probe confirms it. |
| 20976 | `plugins/themes/hooks/bedroom/pieces/sound-mixer.ts` | adopt | A grep for `process.open` or `sound-mixer` in this file found nothing. The stdin semantics of `$.process.open` are unconfirmed. Defer until a probe confirms them. |
| 20977 | `scripts/check-plugin-manifest-presence.sh` | replace (hold) | The script checks that each catalog entry in `.claude-plugin/marketplace.json` has a plugin directory and a `.claude-plugin/plugin.json` (lines 11-60). It refuses catalog sources that resolve outside the repo (line 41). Any replacement must keep the unsafe-source refusal. The native-overlap verdict must come from the owner. |

## Options

1. **Per-item triage (recommended).** Split the batch into follow-ups.
   - Verify and close the `correct` rows with a live-docs check.
   - Park both `adopt` rows until a probe produces evidence.
   - Leave `replace` for the owner.
   - Trade-off: this takes more steps, but it respects the "decision is a person's" gates.
2. **Bulk-skip as unverified.** This is fast, but it risks dropping a real doc error, especially on #20971 and #20973.
3. **Bulk-apply the changelog.** This is not recommended. The rows rest on the changelog alone, which the handoff reasons explicitly flag.

## Verification criteria

- For `correct` rows, cite a docs page or a local probe result for each claim.
- For `adopt` rows, add a probe record, for example in `plugins/harness-ops/skills/behavior-probes/records.md`, before any adoption.
- For `replace`, the owner records the native-overlap verdict and the replacement keeps the path-safety check at line 41.

## Security boundary

Do not weaken the unsafe-source refusal in the manifest-presence script.

## Existing fix

None is confirmed. #20971 looks close to resolved, but it needs verification.
