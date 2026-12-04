# audit-pass: when dispatch is unavailable

The apply-verify step and delegated lanes that mandate subagent dispatch **require** that dispatch.
When the Agent tool is blocked, unavailable, or the probed depth budget does not permit the spawn a
step needs:

1. **Record per-lane verification mode** in the lane's terminating record and the assembled report (`verified` |
   `inline` | `skipped`) for every lane that mandates independent verification.
2. **Mark unverified findings.** Proposals or applied fixes that did not receive an independent
   verifier carry an `(unverified)` marker and are never presented as resolved.
3. **Do not silently complete.** The `skipped` section and report header name dispatch
   unavailability, and the probed depth budget, when either prevented a mandated verification phase.
4. **The main-session pass is the one that survives a lowered depth budget**, because it spawns from
   the top of the session rather than from inside a lane. A run that could verify no lane inline can
   usually still verify the assembled set, so `inline` per lane and a completed Phase 6 verification
   is the ordinary shape on a depth-1 host, not a degraded one. Where the depth limit comes from: [let subagents spawn their own subagents](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents).
