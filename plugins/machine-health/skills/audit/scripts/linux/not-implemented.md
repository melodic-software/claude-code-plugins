# machine-health: Linux scripts not yet implemented

Scaffolding placeholder. Eventually contains:

```text
scripts/linux/
├── Invoke-MachineHealthCheck.ps1   # orchestrator (PowerShell 7 on Linux; bash acceptable for checks)
├── checks/Test-*.ps1        # one per catalog entry with os: ["linux"]
├── remediations/*.ps1       # only those authorized by reference/linux/remediation-policy.md
└── lib/                     # Write-HealthResult, Read-HistoryJsonl, etc.
```

## Contract for the skill runtime

Owned by [`../../reference/linux/not-implemented.md`](../../reference/linux/not-implemented.md) § "What the skill should do on Linux today": detection, the `UNKNOWN` `os-support` report, and the clean exit.

**Do not attempt to execute any script from `scripts/windows/` on Linux.** Those scripts call Windows-only cmdlets and fail noisily.

## Porting guidance

See `../../reference/linux/not-implemented.md` for the full porting checklist. Linux-specific notes:

- **Distro variance is first-class.** Parse `/etc/os-release` and dispatch package-manager checks accordingly. Consider a `distro` field in catalog entries for narrow-scope checks.
- **Language choice per check is flexible.** PowerShell 7 on Linux is fine; bash checks are also acceptable provided they emit the schema from `reference/shared/output-schema.md`. Orchestrator invokes the script and captures stdout; interpreter is irrelevant.
- **Never assume sudo.** Elevation-required checks return `UNKNOWN` with `needs_admin: true`. No interactive prompts, no `sudo -n`: the human decides whether to rerun under sudo ([A note on sudo](../../reference/linux/not-implemented.md#a-note-on-sudo)).

Remove this file once the folder has a working orchestrator and every check in
`reference/windows/check-catalog.md` has a Linux analog or an explicit "not applicable" decision
recorded with its rationale.
