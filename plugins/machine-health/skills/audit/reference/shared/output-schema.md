# Output schema

This skill emits structured JSON at three levels. `catalog/schemas/check-result.schema.json` is the normative CheckResult schema: `Write-HealthResult` enforces it when a check emits a result, and `Assert-CheckResult` enforces it in tests. § 1 summarizes it, and where the two differ, the file wins. Every check script, every remediation script, and the orchestrator must produce output that validates against these schemas. Keeping the schema stable across OSes is the reason `reference/shared/` exists.

## 1. Check result

Emitted by `scripts/<os>/checks/Test-*.ps1`. Exactly one JSON object per invocation, written to stdout unless `-Human` is set.

```json
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "title": "CheckResult",
  "type": "object",
  "required": [
    "id", "category", "os", "ran_at", "severity", "summary",
    "needs_admin", "ran_successfully", "duration_ms"
  ],
  "properties": {
    "id":               { "type": "string", "description": "Catalog identifier, e.g., 'disk-space'." },
    "category":         { "type": "string", "description": "High-level grouping for the report, e.g., 'storage', 'security'." },
    "os":               { "type": "string", "enum": ["windows", "macos", "linux"] },
    "ran_at":           { "type": "string", "format": "date-time", "description": "ISO 8601 with offset." },
    "severity":         { "type": "string", "enum": ["OK", "INFO", "WARN", "CRIT", "UNKNOWN"] },
    "summary":          { "type": "string", "description": "One-line human summary." },
    "detail":           { "type": "object", "description": "Free-form structured data specific to the check." },
    "commands":         { "type": "array", "items": { "type": "string" }, "description": "Reproduction commands the human can run." },
    "needs_admin":      { "type": "boolean" },
    "ran_successfully": { "type": "boolean", "description": "False when the check returned UNKNOWN due to error/timeout." },
    "duration_ms":      { "type": "integer", "minimum": 0 },
    "trend":            { "type": ["object", "null"], "additionalProperties": false, "properties": {
                             "last_run":      { "type": ["string", "null"], "description": "run_id of the run this check last ran in." },
                             "delta":         { "type": ["string", "null"] },
                             "adjusted_from": { "type": ["string", "null"], "description": "Pre-adjustment severity when a trend rule changed it." }
                         }},
    "clamped_from":     { "type": "string", "enum": ["OK", "INFO", "WARN", "CRIT", "UNKNOWN"], "description": "Set by the orchestrator only, on a custom check the custom-check clamp capped: the severity before the cap. Absent otherwise." },
    "notes":            { "type": "string", "description": "Optional. Reason for severity adjustment, caveats, etc." },
    "error":            { "type": ["string", "null"], "description": "Populated when ran_successfully is false." }
  }
}
```

### Example (Windows disk-space WARN with trend)

```json
{
  "id": "disk-space",
  "category": "storage",
  "os": "windows",
  "ran_at": "2026-04-27T09:00:12-04:00",
  "severity": "WARN",
  "summary": "C: at 87% used (13% free)",
  "detail": {
    "volumes": [
      { "drive": "C:", "used_pct": 87, "free_gb": 59.4, "size_gb": 475.8, "filesystem": "NTFS" }
    ]
  },
  "commands": [
    "Get-Volume | Where-Object DriveType -eq 'Fixed'"
  ],
  "needs_admin": false,
  "ran_successfully": true,
  "duration_ms": 412,
  "trend": { "last_run": "2026-04-20T09:00:00-04:00", "delta": "used_pct: +8 vs prior", "adjusted_from": null },
  "notes": "Crossed 85% threshold this week."
}
```

### `detail` of a list-style check: FindingItems

A check that lists items the owner can mute puts each one in `detail.items[]` as a FindingItem,
built by `scripts/windows/lib/New-FindingItem.ps1`:

| Field | Type | Notes |
|---|---|---|
| `key` | string, `^[a-z-]{1,16}:[0-9a-f]{16}$`, or null | FindingKey: `<kind>:<first 16 hex of SHA-256(lower(kind + "\|" + identity fields joined by "\|"))>`; stable across runs. Changing a kind or its identity fields orphans every stored mute, so ship it with a `mutes.json` migration or under a new kind name. Null for an unkeyed item |
| `severity` | `OK`\|`INFO`\|`WARN`\|`CRIT`\|`UNKNOWN` | the item's own reading |
| `muted` | bool | true when `key` was passed in the check's `-MutedKeys`; always false for an unkeyed item |
| `title` | string | display text, sanitized machine text |

An item is unkeyed when its identity fields could not be read (a listener whose program could not
be resolved, a per-version firewall rule whose protocol and port stayed unread): no key is ever
computed from missing data, so the item is listed but cannot be muted, and `unkeyed_reason` says
why. Machine-derived text in `title` and in check-specific fields is capped and has control,
escape and bidi-override characters replaced (`Format-MachineText`).

Check-specific fields sit beside these. The check also emits the scalars `items_count` and
`muted_count`. A muted item stays in `detail.items[]`.

Severity: the check's severity is the worst severity over items with `muted: false`
(`Get-UnmutedSeverity`), combined with the check's system-level rules. A source read records a
ReadState (`ok`, `absent`, `masked`, `denied`, `false-zero` or `error`); a field fed by a state
other than `ok` or `absent` cannot make the check OK.

## 2. Run snapshot (`state/latest.json`)

Emitted by the orchestrator at the end of every run. Overwrites the previous snapshot.

```json
{
  "$schema": "http://json-schema.org/draft-07/schema#",
  "title": "RunSnapshot",
  "type": "object",
  "required": [
    "run_id", "hostname", "os", "os_version", "elevated",
    "run_mode", "checks", "remediations", "discovered_checks", "duration_seconds"
  ],
  "properties": {
    "run_id":            { "type": "string", "format": "date-time" },
    "hostname":          { "type": "string" },
    "os":                { "type": "string", "enum": ["windows", "macos", "linux"] },
    "os_version":        { "type": "string" },
    "elevated":          { "type": "boolean" },
    "run_mode":          { "type": "string", "enum": ["weekly", "on-demand", "first-run"] },
    "dry_run":           { "type": "boolean" },
    "powershell_version": { "type": "string" },
    "checks":            { "type": "array", "items": { "$ref": "#/definitions/CheckResult" } },
    "remediations":      { "type": "array", "items": { "$ref": "#/definitions/RemediationAttempt" } },
    "discovered_checks": { "type": "array", "items": { "type": "object" } },
    "urls_called":       { "type": "array", "items": { "type": "string" }, "description": "Egress allowlist audit trail." },
    "elevated_checks":   { "type": "array", "items": { "type": "string" }, "description": "Present only on a run given -ElevatedResultPath: the check ids whose result came from the elevated pass's file. Empty when the file was refused." },
    "duration_seconds":  { "type": "number", "minimum": 0 },
    "run_stamp":         { "type": ["string", "null"], "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{9}Z$", "description": "UTC, Gregorian, names this run's report and decision page." },
    "report_path":       { "type": ["string", "null"], "description": "The markdown report this run writes." },
    "page_path":         { "type": ["string", "null"], "description": "Where this run's decision page is built; no file is there when the build fails or Node.js is missing." },
    "cadence_deferred_count": { "type": "integer", "minimum": 0, "description": "Checks this run deferred by cadence; the delta against the prior run discloses them." },
    "new_finding_keys":  { "type": "array", "items": { "type": "string" }, "description": "Present only on a -Scheduled run: the unmuted FindingKeys under each check whose previous latest.json entry lists detail.items and is not SKIPPED, and does not hold them. Empty on a first run." },
    "discovery_path":    { "type": "string", "description": "Present only on a -Scheduled run: <OutputBase>/reports/discovery-<run_stamp>.md, the research notes the audit session writes for the new findings; the report and the decision page name it." }
  }
}
```

### Example (weekly run)

`checks` and `remediations` are shown empty for brevity; each element is the § 1 / § 3 object.

```json
{
  "run_id": "2026-04-27T09:00:00-04:00",
  "hostname": "WORKSTATION-01",
  "os": "windows",
  "os_version": "10.0.26100",
  "elevated": false,
  "run_mode": "weekly",
  "dry_run": false,
  "powershell_version": "7.4.6",
  "checks": [],
  "remediations": [],
  "discovered_checks": [],
  "urls_called": ["https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json"],
  "duration_seconds": 247,
  "run_stamp": "2026-04-27T130000000Z",
  "report_path": "X:/Profile/Documents/MachineHealth/reports/health-2026-04-27T130000000Z.md",
  "page_path": "X:/Profile/StateBase/views/checkup-2026-04-27T130000000Z.html",
  "cadence_deferred_count": 0
}
```

## 3. Remediation attempt

Emitted by `scripts/<os>/remediations/*.ps1` and embedded in the run snapshot.

```json
{
  "title": "RemediationAttempt",
  "type": "object",
  "required": ["id", "target", "attempted_at", "succeeded", "before", "after"],
  "properties": {
    "id":            { "type": "string", "description": "Remediation identifier, e.g., 'restart-stopped-service'." },
    "target":        { "type": "string", "description": "What was acted on, e.g., service name, path." },
    "finding_id":    { "type": "string", "description": "The check result id that justified this remediation." },
    "attempted_at":  { "type": "string", "format": "date-time" },
    "succeeded":     { "type": "boolean" },
    "before":        { "type": "object", "description": "State captured before action." },
    "after":         { "type": "object", "description": "State captured after action." },
    "bytes_freed":   { "type": ["integer", "null"] },
    "error_code":    { "type": ["integer", "null"], "description": "Win32 error code of a failed Start-Service, null when it reported none. 5 is access denied. Only 'restart-stopped-service' emits it." },
    "error":         { "type": ["string", "null"] }
  }
}
```

### Example (`restart-stopped-service` on a stopped Automatic service)

```json
{
  "id": "restart-stopped-service",
  "target": "W32Time",
  "finding_id": "services",
  "attempted_at": "2026-04-27T09:02:41-04:00",
  "succeeded": true,
  "before": { "status": "Stopped", "start_type": "Automatic" },
  "after": { "status": "Running", "start_type": "Automatic" },
  "bytes_freed": null,
  "error_code": null,
  "error": null
}
```

## 4. History line (`state/history.jsonl`)

Compact. One line per run. Append-only, never rewritten.

```json
{
  "run_id": "2026-04-27T09:00:00-04:00",
  "hostname": "...",
  "os": "windows",
  "elevated": false,
  "severity_counts": {
    "storage":  { "OK": 0, "INFO": 0, "WARN": 1, "CRIT": 0, "UNKNOWN": 0 },
    "security": { "OK": 3, "INFO": 0, "WARN": 0, "CRIT": 0, "UNKNOWN": 0 }
  },
  "remediation_counts": { "attempted": 1, "succeeded": 1, "failed": 0 },
  "restarted_services": ["W32Time"],
  "duration_seconds": 247,
  "checks_ran": ["disk-space", "event-log-errors"],
  "check_severities": { "disk-space": "WARN", "event-log-errors": "OK" },
  "top_metrics": { "disk-space.used_pct": 87 }
}
```

`checks_ran` lists the ids of the checks that produced a usable result this run. Cadence-skipped, script-missing, and failed-dispatch (timeout / no output / invalid JSON) checks are absent, so a failed run does not defer the next one. It is the authoritative per-check "when did it last run" signal for cadence selection and `trend.last_run`.

`check_severities` maps each id in `checks_ran` to its final severity, after trend, correlation, and the custom-check clamp. The clamp counts a custom check's clean (OK or INFO) runs from it (`catalog-overlay.md`, "Custom checks"). Lines written before this field existed lack it, and count as no evidence.

`restarted_services` lists the services this run's `restart-stopped-service` remediation restarted. The orchestrator reads it from the two lines before a run to find a service restarted in 3 consecutive runs. Lines written before this field existed lack it, and count as no restart.

`top_metrics` is a small denormalization so trend queries don't rehydrate every run's full JSON. It captures every scalar detail key of every check that ran, keyed `<check.id>.<detailKey>`; the trend engine reads one well-known key per check (`Get-TrendRelevantKey`), and the `drivers` repeat rule reads `drivers.code_integrity_event_count` and `drivers.code_integrity_newest_event_unix`. A scalar that must survive into history is a number, bool, or plain string: `ConvertFrom-Json` turns an ISO-8601 string into a DateTime, which the flattener drops.

## Timestamp and text encoding

- Timestamps are always ISO 8601 with offset (`yyyy-MM-ddTHH:mm:sszzz`). `(Get-Date).ToString('o')` in PowerShell.
- All files are UTF-8 without BOM unless the file is written by `Out-File`/`Set-Content`, in which case pass `-Encoding utf8`.
- `state/history.jsonl` is LF-terminated regardless of host OS; git and most tools handle this cleanly.
