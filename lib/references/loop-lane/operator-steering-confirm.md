# Operator steering through GitHub state: confirm

**Hold a PR (merge lane).** `do-not-merge` is the only cross-lane hold, and
[Cross-lane PR hold](escalation-pr-hold-rules.md) owns its rules. The commands, in the order that section
requires (freshness read, hold, then explanation):

```bash
gh pr view <n> -R "$R" --json state,mergedAt
gh pr edit <n> -R "$R" --add-label do-not-merge
# Only when the PR is in the merge queue:
gh api graphql -f query='mutation($id: ID!) { dequeuePullRequest(input: {id: $id}) { clientMutationId } }' \
  -f id="$(gh pr view <n> -R "$R" --json id -q .id)"
gh pr comment <n> -R "$R" --body "Held by operator: <reason>.
<!-- pr-hold reason=<reason> -->"
```

`babysit-loop` respects the label at every tier and rung; only `--strip-do-not-merge` typed into
that lane's own invocation overrides it. Remove the label to release the PR; an eval hold is
released by its record or by the cannot-compare route in
[evals.md](../../../docs/review/evals.md#scope-execution-and-credentials) ([Cross-lane PR hold
notes](escalation-pr-hold-notes.md)).

**Run a PR's plugin evals.** Dispatch
[`pr-run-plugin-evals.yml`](../../../.github/workflows/pr-run-plugin-evals.yml) via `workflow_dispatch` on
the default branch (in `mode=compare` for a PR head, or `mode=suite` for default-branch verification),
scoped to the affected cases (`case`, `cases`, or `tag`) under a per-run cost ceiling. Only a listed
human may dispatch a compare run, a compare run starts only on a PR that carries `do-not-merge`
(hold it as above first), and compare mode refuses a plugin when it changes anything outside
eval case files, skill/agent markdown, or tests.

```bash
gh workflow run pr-run-plugin-evals.yml -R "$R" --ref main \
  -f mode=compare -f pr=<n> -f head-sha=<sha> -f target=plugins/<name> \
  -f cost-cap-usd=5 -f cases="<case-names>"
```

**Pause a lane: no GitHub control exists.** `paused_until` is written by the lane itself before a
rate-limit pause and means "do not read my silence as death"; no lane reads it as an instruction.
The nearest GitHub-state lever is deliberately leaving the lane no work: park its remaining issues or hold its PRs. A
standing lane then idles; a drain lane stops at its drain-terminal state ([invariants-pacing.md](invariants-pacing.md)) once every remaining
item is human-gated or escalated and no PR is in flight.

**Stop a lane: no GitHub control exists.** Stopping is a session action on the lane's own host:
`/harness-ops:lanes stop <lane>` there, reached from another machine through `/fleet:reach`.

## Confirm-then-record

This repository's confirm-then-record pattern for a lane's external write is two cross-lane rules from
this convention, with no state word beyond the one the telemetry read-back reports:

- **`UNREPORTED` is the state for a write that cannot be proven.** A branch that ends without a
  verified body reports `UNREPORTED` and does nothing that assumes the write landed ([invariants-telemetry-comment.md](invariants-telemetry-comment.md)).
- **Record first, marker second.** The record is written before the marker that suppresses a repeat,
  so an unproven stop re-escalates, a duplicate a person discards, and never loses the signal ([escalation-record-write-contract.md](escalation-record-write-contract.md)). That is the failure direction chosen.

A check-then-act dedupe does not cover two runs that overlap. Every posting lane, marked covered by a
`concurrency:` group, by another atomic claim, or uncovered, is listed in
[`posting-lanes.md`](posting-lanes.md). A reconciliation pass and a two-phase in-progress record are
out of scope.
