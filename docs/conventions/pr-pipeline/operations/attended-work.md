# Attended work

Work that needs the owner present gets the `attended` label (owner decision 2026-10-28): a manual
step on external state an agent cannot safely run or test, of a class `attended.classes` lists. It is
separate from `host-run`, an unattended agent run on a host, and from the human-gated role label
(`needs-human`), an owner decision.

- **Elaboration.** An exact elaboration
  ([`elaborate.mjs`](../../../../.github/scripts/intake-triage/elaborate.mjs)) ends its criteria with one
  plain line, never a task-list line: `External state: none`, `External state: iac (<owner/repo>)`
  or `External state: manual (<class>: <what>)`. The model reads the classes from its context,
  which `--select` fills from `attended.classes`, and `--apply` refuses a `manual` class not
  listed there. No keyword in the issue text sets the line.

- **Admission.** `attended` is a `refuse-labels` entry, parked at Work status `confirmed`, never
  `needs-owner-decision`. An issue whose counted elaboration records `manual (...)` is refused
  the same way, and admission adds `attended` and says why. `iac (<repo>)` routes nothing: that
  repository's preview and deploy flow is the gate.

- **Holds downstream.** work-unblock counts `attended` among its holds, so no sweep sets
  `agent-ready` on an issue carrying it, or on a `deferred` one whose newest `attended`
  event is a removal by anyone but a listed human. Its re-admission paths park an attended refusal
  at Work status `confirmed` with `attended`, as admission does. resolve-issue and apply-issue-patch
  list `attended` in `labels-absent`, so a run neither starts nor commits on it.

- **Removal.** Only a listed human lifts it. While the newest `attended` event is a removal by
  anyone else, the lanes App included, admission refuses as if the label were on. Once a listed
  human removed it after the elaboration, the elaboration's `manual (...)` line no longer refuses. To
  resume a parked issue once the step is done, a listed human removes `attended` and posts a
  `**Decision recorded.**` comment, which sends it back through intake (`intake-reenter`).

- **Mid-run.** A resolve-issue run that reaches such a step stops with the `manual-external` code,
  whose `attended` route adds the label and sets Work status off `agent-ready`
  ([`stop-routes.json`](../../../../.github/scripts/work-resolve-issue/stop-routes.json)).
