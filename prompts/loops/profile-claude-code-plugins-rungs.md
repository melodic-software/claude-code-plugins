# Profile tier and merge rung policy

Supplement to [`loop-lane-profile-claude-code-plugins.md`](loop-lane-profile-claude-code-plugins.md).

## Tier is not the rung

`autopilot` is the maximum tier the prompt can set, widening discovery scope, fixing, thread resolution, draft elevation, barrier handling and escalation posture. It does not raise standing merge authority, which binds from tracked config.

One skill exception exists: typing both `autopilot` and `--merge c3-this-run` widens that single invocation's merge rung to C3. The merge lane here passes `--merge human-only` and never supplies `--merge c3-this-run`, leaving it dormant; do not swap `{{MERGE}}` for that raise token in unattended launches (#6202).

Both knobs stay independent:

- **Tier `autopilot`**: `{{TIER}}` in the profile table (already maximal).
- **Merge rung**: one line in `docs/conventions/source-control.yaml` on `main` (currently `c2-mechanical` per #6202 item 22). Raising it follows #1388: amend the guardrail contract first, then update tracked config, never the reverse.

`full-autonomy` adds nothing over `c3-autonomous` (both require every promotable cell and admit the same PRs). C5 `untrusted-provenance` (fork PRs and outside contributions) is excluded unconditionally by any rung, config or argument.

Governing policy sits in `plugins/autonomy/reference/guardrails.md` and `plugins/autonomy/reference/guardrails/work-classes.md` (predicate thresholds are suggested defaults; ratifying rung changes ahead of them is recorded in the contract). Automatic fail-closed demotion (on post-merge failure, human revert or verification divergence) remains wired into the lane's merge partition. No rung reads a work class: unlabeled items partition identically, and a `Work-class: C<n>` body trailer is operator context only.

## Merge override

`--merge human-only` stays deliberate here until promotion evidence qualifies. Although `docs/conventions/source-control.yaml` resolves `c2-mechanical`, ratification ran ahead of suggested evidence predicates and zero autonomous merges have been recorded under telemetry. An invocation flag can always lower the effective rung below tracked config, never raise it; drop `--merge human-only` only after telemetry satisfies the babysit-loop promotion-evidence predicate.
