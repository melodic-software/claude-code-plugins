# Long-task measurement set

The long-task set measures a prompt, effort or model change on this fleet's own long agentic
tasks, with per-run tokens, `/usage` figures, wall time, pass or fail, and lead-agent wait
counts. `claude plugin eval` cannot host it: it has no custom-code graders and never loads a
project's `CLAUDE.md` or `AGENTS.md`. The set and its runner live in
[`plugins/evals/long-tasks/`](../../../long-tasks/README.md); that README is the reference for the
tasks, the arm file, the isolation each run gets, and every result field.

## The action

- `long-tasks <arm-a>`: run one arm. Dry-run first, then run, both from the repository root:

  ```bash
  python3 plugins/evals/long-tasks/run_arm.py --arm <arm-a> --reps 3 \
    --out .work/long-tasks/<UTC stamp> --dry-run
  python3 plugins/evals/long-tasks/run_arm.py --arm <arm-a> --reps 3 \
    --out .work/long-tasks/<UTC stamp>
  ```

- `long-tasks <arm-a> <arm-b>`: add `--pair <arm-b>` to the same command so the arms interleave,
  then compare them with the decision's pre-written minimum effect:

  ```bash
  python3 plugins/evals/long-tasks/compare.py .work/long-tasks/<stamp>/<arm-a name> \
    .work/long-tasks/<stamp>/<arm-b name> --min-effect output_tokens=0.15
  ```

- With no arm, list `plugins/evals/long-tasks/arms/` and ask which arm to run.

Every run is a model call on the account's plan. State the run count (tasks x reps x arms) and the
pilot's measured `latency_s` before a sweep. Results stay in `.work/`, never in a commit. Report a
comparison's verdict line by line, noise margin included, and say `n too small to call` when it
says so.
