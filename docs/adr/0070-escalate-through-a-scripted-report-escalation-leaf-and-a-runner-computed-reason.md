# Escalate through a scripted report-escalation leaf and a runner-computed reason

- Status: accepted
- Date: 2026-10-12
- Superseded in part by `.github/scripts/pr-unblock/report-escalation.sh` and its
  `escalation-routes.json`: Decision 2's four-value `escalation-reason` enum (the routing table
  lists many more reasons), and Decision 3's label on every escalation and three comment tries (a
  `fail` route adds no human-gated label, and the comment goes out once).

## Context

When `resolve-conflicts` cannot finish a merge, the PR goes to a person through the loop-lane
contract: the human-gated role label plus a machine-marked comment
([loop-lane README, "2. Escalation contract"](../contracts/loop-lane/README.md#2-escalation-contract)). The leaf's
`mutate-branch` grant holds `pull-requests: read` and `issues: read`, so it cannot label or comment
([`effect-grants.json`](../../.github/actions/resolve-config/effect-grants.json)). The activity's
`verdict.json` is written after untrusted processing in the same job and is never trusted
([ADR 0148](0148-adopt-composable-ci-workflows-factory-architecture.md) Decision 6, formerly ADR 0053
point 4).

## Decision

1. **A separate scripted leaf.** `report-escalation` is a script leaf with effect
   `publish-artifact`, no model, `reads-untrusted: false`. Its row in `activity-rules.json`
   forbids `mutate-branch` and `merge`
   ([ADR 0148](0148-adopt-composable-ci-workflows-factory-architecture.md) Decision 6, formerly ADR 0067). The pr-unblock caller
   runs it as its own job after `resolve-conflicts`, only when that job set a reason and was not
   cancelled. Basis: [`pr-pipeline.yaml:33-39`](../conventions/pr-pipeline.yaml);
   [`activity-rules.json:5-8`](../../.github/actions/resolve-config/activity-rules.json);
   [`pr-unblock-resolve-conflicts.yml`](../../.github/workflows/pr-unblock-resolve-conflicts.yml), job `report-escalation`.
2. **The reason comes from runner steps only.** The write runner's `escalation-reason` output is
   one of `protected-path-conflict`, `workflow-staged`, `repeat-cap` or `unresolved-conflict`, set
   by `prepare.sh` before any model turn or by `post.sh` after it, never from model text. The
   skill escalates by leaving the conflict unresolved. The caller passes the value as the
   escalation job's `escalation-reason` input, which the runner's first step checks against that
   enum, and hands the script as `ESCALATION_REASON`. Basis:
   [`pr-run-activity-write.yml`](../../.github/workflows/pr-run-activity-write.yml): the
   `escalation-reason` input and output, the enum check in the `Assert the lanes App sender id, default branch and
   inputs are set` step, and `ESCALATION_REASON` in the `Run the script activity` step.
3. **The script writes nothing from the model.** It reads only the trusted base and the API,
   adds the label before the comment, keys the comment's resume marker to the gated head SHA,
   tries the comment three times, and writes nothing when the label and a lanes-bot marker for the
   same head are already there. Basis:
   [`report-escalation.sh`](../../.github/scripts/pr-unblock/report-escalation.sh).

## Alternatives considered

- **Widen `mutate-branch` with PR and issue write.** Rejected: every branch-writing activity would
  gain the grant, and `effect-grants.json` is trust root. Basis:
  [`effect-grants.json`](../../.github/actions/resolve-config/effect-grants.json); pr-pipeline
  README, "Trust-root paths".
- **Escalate through the check run only.** Rejected: no label means the attend-queue never sees
  the item, so the loop-lane contract is not met. Basis: loop-lane README, "2. Escalation
  contract".
- **An `escalation` object in `verdict.json`.** Rejected: the verdict is untrusted, so its reason
  and resume key would be model-influenced text in a comment. Basis: [ADR 0148](0148-adopt-composable-ci-workflows-factory-architecture.md) Decision 6 (formerly ADR 0053 point 4).

## Consequences

- Each escalation costs a second job and a second mint. Basis: `pr-unblock-resolve-conflicts.yml`, job
  `report-escalation`; ADR 0058 point 3.
- A forged reason can only cause an escalation, which is the fail-safe direction. Basis:
  judgment, from point 2: the input passes only the enum, and every value escalates.
- The resume key is the gated head SHA alone. The script always escalates on that head: dropping
  an escalation whose PR head moved could strand a conflicted PR, because pr-unblock has no `pull_request`
  trigger to start a run on the new head
  ([#7172](https://github.com/melodic-software/claude-code-plugins/pull/7172)).
- The job runs under `!cancelled()`, not the default `success()`, so a later red step in the
  `resolve-conflicts` run, such as a failed verdict upload, still escalates
  ([#7227](https://github.com/melodic-software/claude-code-plugins/pull/7227)).
