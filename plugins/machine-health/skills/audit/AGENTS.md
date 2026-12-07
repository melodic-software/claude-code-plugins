# machine-health audit skill: contributor conventions

Read [`README.md`](README.md) before editing this skill:

- Layout under `reference/` or `scripts/`: [Separation of semantics from implementation](README.md#separation-of-semantics-from-implementation)
- Check scripts (JSON stdout + `-Human` `Write-Host`): [Dual-invocation scripts](README.md#dual-invocation-scripts)
- Stateless checks vs `Invoke-MachineHealthCheck.ps1` owning `state/history.jsonl`: [Stateless checks, stateful orchestrator](README.md#stateless-checks-stateful-orchestrator)
