# confirm: multi-worker live drive

Read when resolved `live_workers` is greater than `1` (or when planning a multi-worker live drive)
in Stage 2 step 1 of [SKILL.md](../SKILL.md):

- **Disjoint split:** split disjointly by feature-map entry points (never more workers than entry
  points; each worker invokes `/testing:run-e2e` (if enabled) for its share only; no feature map ->
  1 worker, explain).
- **Local multi-worker gate:** local multi-worker requires a Workspace environment entry in
  `docs/conventions/workspace-environment.md` on origin's default branch and trusted input (unless
  on a cloud host with passing stage-start probe); otherwise run 1 worker and report requested
  count + reason (no Workspace environment entry on origin's default branch, or untrusted stage).
- **Isolation:** use isolated linked worktrees (`/source-control:worktree` (if enabled)) and
  per-worker session names.
- **Merged checks and refresh:** check missing entry points on the merged report; skip per-worker
  feature-map refresh and run it once over the merged report.
- **Resource reporting:** report measured Agent tokens and wall time per worker (never estimates or
  price/cost; [agent-sdk](https://code.claude.com/docs/en/agent-sdk/typescript#agent-2)).
