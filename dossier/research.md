# Research: issue #21114, harness-ops changelog v2.1.335 (11 handoff items)

## Scope and limits

This was a read-only pass. I read the staged context and grepped the repository for 2.1.335 references. I did **not** fetch the upstream changelog or verify each item's file. The schema `packages/factory-core/src/slices/dossier/dossier-research.schema.json` does not exist in this checkout, so I followed the output shape given in the task.

## Findings

- The issue is a batch of 11 `upstream-apply-changelog` handoff items: 1 `replace` (#20811) and 10 `adopt` (#20812 to #20821). Its "Done when" is that an owner decides adopt, correct, replace or skip for each item (`.factory-context/context.json`, body).
- No item is shown to be already satisfied on `main`.
  - The only 2.1.335 reference in docs or skills is a probe note in `plugins/harness-config/skills/audit-permission-state/reference/criteria.md:243`. It says a 2.1.335 auto-mode probe kept narrow `Bash` rules.
  - `docs/contracts/hook-enablement/README.md:21-25` is still recorded as of 2026-11-24 on Claude Code 2.1.331.
  - `docs/cited-source-preview-mod.md:87` is as of 2026-11-28 on 2.1.332.
  - Other records are on older versions: `docs/adr/0134-read-attendance-from-one-shared-native-predicate.md:17` (2.1.331), `docs/adr/0086-bound-the-sql-server-read-tier-by-a-read-only-principal-and-fixed-registrations.md:416` (2.1.333) and `docs/extensibility-contract-smoke-tests.md:168` (2.1.334).
  - These are stale-record candidates, not proof that the items are done.

## Options per item class

1. **Replace (#20811).** The item says a native-overlap verdict is written by a person, or by a session acting on the owner's recorded direction.
   - Recommendation: do not decide this in an automated lane. Leave it for the owner.
2. **Adopt, security-relevant (#20816 hook-enablement policy floor, #20817 cloud hook escaping plugin folder, #20819 and #20820 computer-use permission approval lifetime, #20821 MCP posture audit).**
   - Option A: re-probe on 2.1.335 and bump the as-of date and version in the record. This is the safest option, and its cost is a probe per item.
   - Option B: adopt on the changelog text alone. This is faster, but the handoff reasons say the verification level `light` left these rows unverified, so it is the weaker choice.
   - Recommendation: Option A, with a person approving each.
3. **Adopt, lower-risk (#20812, #20813, #20814, #20815, #20818).**
   - #20815 touches managed-policy plugin state, so treat it as security-adjacent.
   - Recommendation: batch the verification into one follow-up per owner plugin. `docs/native-surfaces/records.json` and the cloud-fleet doc sit outside any one owner plugin and need a repository-level owner.

## Verification criteria

- Each item has a recorded disposition (adopt, correct, replace or skip).
- Each adopt edit updates the as-of date and version, and cites the upstream changelog entry (`https://code.claude.com/docs/en/changelog#2-1-335`) or a probe result.
- Follow-up issues are filed or closed.

## Recommendation

Apply the human-gated label. Do not auto-adopt. A person should decide on #20811, and a person should approve the five security-relevant items after a 2.1.335 probe.
