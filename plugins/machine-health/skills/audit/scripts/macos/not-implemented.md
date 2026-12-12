# machine-health: macOS scripts not yet implemented

Scaffolding placeholder. Eventually contains:

```text
scripts/macos/
├── Invoke-MachineHealthCheck.ps1   # orchestrator
├── checks/Test-*.ps1        # one per catalog entry with os: ["macos"]
├── remediations/*.ps1       # only those authorized by reference/macos/remediation-policy.md
└── lib/                     # Write-HealthResult, Read-HistoryJsonl, etc.
```

## Contract for the skill runtime

Owned by [`../../reference/macos/not-implemented.md`](../../reference/macos/not-implemented.md) § "What the skill should do on macOS today": detection, the `UNKNOWN` `os-support` report, and the clean exit.

**Do not attempt to execute any script from `scripts/windows/` on macOS.** Those scripts call Windows-only cmdlets and fail noisily.

## Porting guidance

See `../../reference/macos/not-implemented.md` for the full porting checklist. Short version:

- Semantics stay in `reference/shared/`, with no changes.
- Add `reference/macos/check-catalog.md` and `reference/macos/remediation-policy.md`.
- Write `scripts/macos/Invoke-MachineHealthCheck.ps1` mirroring Windows orchestrator responsibilities.
- Write one `checks/Test-*.ps1` per seeded catalog entry (port each Windows check to its macOS equivalent; mark not-applicable checks with rationale in the catalog).
- PowerShell 7 runs natively on macOS; check scripts stay in PowerShell for language parity with Windows. Helpers in `lib/` copy with near-zero changes.

Remove this file once the folder has a working orchestrator and every check in
`reference/windows/check-catalog.md` has a macOS analog or an explicit "not applicable" decision
recorded with its rationale.
