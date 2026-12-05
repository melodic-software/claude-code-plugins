# Research: #21115 harness-ops changelog v2.1.336, review 7 handoff items

Source: `.factory-context/context.json:3-8`. This is a read-only research pass. Nothing was written to the repo and no labels were applied.

## Scope and nature

The issue is a batched checklist of 7 `upstream-apply-changelog` handoff items. Its "Done when" says: "Owner decides disposition (adopt, correct, replace, or skip) for each listed item and linked follow-ups are filed or closed" (`.factory-context/context.json:7`). This is an owner-decision task. There is no design problem to solve and no code to write until the owner decides.

## Items and grounded findings

| Issue | Kind | Path | Handoff reason |
|---|---|---|---|
| #20971 | correct | `plugins/context-usage/reference/reader-contract.md` | unverified, light verification |
| #20972 | correct | `plugins/plugin-quality/scripts/context-zone.sh` | unverified, light verification |
| #20973 | correct | `plugins/harness-ops/skills/audit-performance/reference/known-performance-issues.md` | unverified, true half rests on the changelog alone |
| #20974 | correct | `docs/upstream/platform-claude-com-prompting-claude-fable-5-2.md` | unverified, true half not cited from a docs page |
| #20975 | adopt | `plugins/evals/skills/plugin-eval/SKILL.md` | adopt is a decision; defer pending probe, docs do not yet document the variable |
| #20976 | adopt | `plugins/themes/hooks/bedroom/pieces/sound-mixer.ts` | adopt is a decision; defer pending probe, stdin semantics of `$.process.open` unconfirmed |
| #20977 | replace | `scripts/check-plugin-manifest-presence.sh` | hold: a native-overlap verdict is written by a person or by a session acting on the owner's recorded direction |

- **Version anchor.** `docs/upstream/claude-code-native-surfaces.min.json:3` records `cli_version` 2.1.336, so the repo snapshot is at the version the issue targets.
- **#20971 (context-usage).** The reader contract already describes the 2.1.336 change. At `plugins/context-usage/reference/reader-contract.md:186` the percentage is computed over the auto-compact window, "the status line's meaning from Claude Code 2.1.336 on". At `:205` the basis is described as changing from `context_window_size` to the auto-compact window. At `:605` it links to the changelog. `plugins/context-usage/CHANGELOG.md:20` records the matching breaking change. The doc therefore seems current, but no verifier has re-checked it. A light re-verification could close it as "skip, already correct". That is a suggestion, not a finding.
- **#20972 to #20974.** I did not re-verify these in this pass. Each needs a check against the current tree and against a docs page. #20973 and #20974 additionally need a docs citation for the half that currently rests on the changelog alone.
- **#20975 and #20976.** Both are blocked on external probes. For #20975, the variable is undocumented. For #20976, the stdin semantics of `$.process.open` are unconfirmed. Adopting before the probes would build on unverified behavior.
- **#20977.** The hold text says only a person, or a session acting on the owner's recorded direction, may write a native-overlap verdict. An automated lane must not decide it.

## Options

1. **Per-item owner triage (recommended).**
   - The owner records a disposition on each linked issue, then ticks the checklist.
   - Trade-off: it needs human time, but it respects the stated gates.
2. **Automated re-verification of the 4 `correct` items, then owner confirmation.**
   - A lane re-checks each row against the tree and cites docs pages.
   - It removes the "unverified" reason but not the need for a decision.
   - Verification criterion: each row cites a local `path:line` or a docs URL.
3. **Probe first for the `adopt` items.**
   - Run the probes for #20975 and #20976 in a sandbox, then decide.
   - This needs a mutating or experimental run, so it is outside this read-only lane.
4. **Auto-decide `replace`.** Rejected, because the hold on #20977 forbids it.

## Security and boundary notes

- Unattended lanes must not make adopt or replace decisions. Those are owner-gated per the handoff reasons.
- The task asks for a human-gated label to be applied when a decision is needed. I could not confirm the repo's label name. A grep of `AGENTS.md` for common names found no match. I applied no label, so the orchestrator or a person should do so.

## Verification criteria for closing

- Each of #20971 to #20977 has a recorded disposition: adopt, correct, replace, or skip.
- Follow-up issues are filed or closed.
- Every `correct` item cites a docs page or a local `path:line`.
- The adopt probes in #20975 and #20976 are completed and recorded before any adoption.

## Existing-fix check

I did not detect a confirmed fix. #20971 looks already current, but it is unverified, so I did not set `existing_fix_detected`.

## Gaps

- `packages/factory-core/src/slices/dossier/dossier-research.schema.json` does not exist in this checkout. The output follows the provided tool schema.
- `dossier/` has no existing files.
