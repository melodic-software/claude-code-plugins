# Known gaps that outlive any one repository

- **A stopped lane relaunches only on a registered schedule.** A cycle-budget
  hit, crash, or harness restart writes a restart-request to the lane's
  telemetry. `/harness-ops:lanes` `consume-restarts` relaunches the lanes that
  carry one, but only from an OS schedule the operator registers
  (`consume-restarts print-schedule`); until then the operator restarts them.
  `/schedule` is the wrong fix: it creates cloud Routines with no access to
  local checkouts.
- **Account rotation is detected only when attributable.** The rate-limit
  snapshot is last-writer-wins and carries `account.email` only when its
  writer could attribute the reading, so a paused lane catches a switch
  through the floor's Account switch rule but misses one it cannot
  attribute. Rotate only at session boundaries, never mid-cycle, or a
  fresh account's healthy windows can reach a lane running on an
  exhausted one.
- **A decision-pending label other than `needs-owner-decision` does not
  park an item.** `wit_filter_frontier` floors that fixed label and Work
  status `needs-owner-decision` (work-item-tracker `lib/labels.sh`), and takes the
  human-gated label as a parameter resolved from `config.role_labels`; no
  binding exists for another decision-pending string, which is why 3b
  resolves that one live from `gh label list`. The frontier cannot exclude a
  label it has no binding for, so an item wearing only such a label stays
  selectable by the worker lane. 3b's normalization step is a convention, not an enforcement:
  until a decision-pending binding exists, nothing prevents a worker cycle
  from claiming a classified item between one burn-down and the next.
- **Raw intake has two unserialized owners.** The attended queue's `[intake]`
  bucket and the worker lane's cycle-step-2 intake sweep both run
  `/work-items:triage` over the same untriaged population, the worker's pass
  with autonomous mutation authority. Neither triage's documented flow nor
  that sweep contains a claim step for an intake row, because the claim
  protocol (assignee plus lease) covers executing a work item, not triaging
  one. So a standing worker and an open attended queue can recommend from different
  snapshots and race label and comment edits on the same item, last write
  winning. Nothing serializes them: keep the attended queue's intake pass and
  the worker lane's sweep off one repository at the same time, or accept the
  race.
- **C2 auto-merge may lack its promotion evidence.** The autonomy matrix
  specifies ≥20 autonomous C2 completions over ≥14 days with 100%
  deterministic-gate pass and 0 human-reverted merges before the C2
  auto-merge cell is eligible. Adoption of the tracked config is the
  loop-lane convention's ratification path, but the evidence predicate is
  separate. Check whether your repo has it before treating auto-merge as
  earned rather than merely enabled.

---
