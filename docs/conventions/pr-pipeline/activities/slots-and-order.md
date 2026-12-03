# Slots and order

A lane's `slots:` list names the activities it runs. Stage order is fixed by the table above; the
order inside a lane comes from config:

- Mutating slots run one at a time, in list order.
- Read slots run in parallel, each after the slots named in its `needs:`.
- A slot may replace its activity's `applies-when` or set `enabled: false`.

`refine`'s plan groups its passes into batches by `order` and `group`
([Refine before review](../stages/refine.md)); a format pass takes the highest `order` and
`group: serial`, because earlier passes change whitespace, and its first job waits on the earlier
batches.
`verify` runs on the refined commit; a push during `fix` makes earlier verify results stale,
and verify reruns on the new head. `refine` does not rerun on `fix` pushes.

The schema checks each file's shape. The config reader also rejects:

- an activity whose `effect` or `gating` the lane's row in `lane-rules.json` forbids, such as a
  branch-writing activity in `pr-verify` or a `merge` effect outside `pr-merge`;
- a leaf whose `effect` its row in
  [`activity-rules.json`](../../../../.github/actions/resolve-config/activity-rules.json) forbids; a
  leaf with no row is valid;
- a lane whose `stage` differs from its `lane-rules.json` row, or a lane with no row;
- a `needs:` entry naming an activity that is not in the same `slots:` or `children:` list;
- a composite child that is undefined or itself a composite, a composite that contains itself, or
  a leaf that appears twice in one lane;
- `prepare` with an effect its mode does not take;
- an `applied-by` target that is not a script activity, a `patch` target without
  `prepare: apply-patch`, or a lane holding the producer without the target in a slot that
  needs it;
- a [patch rules](patch-rules-refusals.md) row that does not refuse the universal set, or that commits with
  the base as a parent and whose `allow` is not exactly `[merge-result]`;
- a lane or activity name missing from the vocabulary ([Names](../operations/names-and-versioning.md));
- an activity named `run` or `report`, `pr-run-activity`'s own job names;
- any `extends:` value ([Not settled yet](../operations/names-and-versioning.md)).

The reader adds no path to `merge.diff-check.denied-paths`: it resolves the config's own list,
each entry once.
