# The pr-merge lane: branch and queue

  What is left with every switch off: a lane pull request may change the merge gate, the
  workflows and their tokens, these lane rules, skills, hooks, agent instructions and CI checks,
  at any size; a trusted-actor widening still waits for the owner.
  The brakes that remain are the verifier verdict, the kill switch, the fork and Dependabot
  refusals, lane authorship with one closing issue, the review evidence and the demotion stop;
  setting `merge.report-only` back to true stops every merge. A verdict reads the diff only and runs no changed code, and a pull request
  that weakens a later run's gate (this file, the gate, `pr-merge.yml`) is judged by the gate as
  it stood at its base.

- **Kill switches.** The lane token cannot read Actions variables, so the workflow checks the
  switches itself and passes `--lane-kill-switch proceed`. A missing value or any other value
  stops the lane. The value is read once per run, and a stopped run cannot dequeue: to stop at
  once, cancel the running pr-merge run and dequeue the lane's pull request by hand.

- **Cap variable.** For the same reason the workflow passes `CLAUDE_LANES_MERGE_RUNG_CAP` from its
  `vars` context as `--lane-rung-cap`. Empty (unset) is no cap; `off`, `merge` or `merge-reviewed`
  (or the aliases `C2` and `C3`) caps the rung;
  a missing flag or any other value holds the rung at `off`.

- **Post-merge check and merges in flight.** Only merges the agent identity enqueued count. A
  merge by a person or by another App, such as a release pull request, is not the lane's. An
  agent session's merge through the owner login is recorded on its own path and changes no lane
  state ([Merge paths](../operations/merge-paths.md)).
