#Requires -Version 7.4
<#
.SYNOPSIS
Check: Defender status + threats. Emits a CheckResult JSON on stdout.

See reference/windows/check-catalog.md#5-defender-status--threats for rubric.
#>
[CmdletBinding()]
param(
    [switch]$Human,
    [string[]]$MutedKeys = @()
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\Write-HealthResult.ps1')
. (Join-Path $PSScriptRoot '..\lib\Get-WorstSeverity.ps1')
. (Join-Path $PSScriptRoot '..\lib\New-FindingItem.ps1')
. (Join-Path $PSScriptRoot '..\lib\New-DefenderExclusionItem.ps1')
. (Join-Path $PSScriptRoot '..\lib\Get-DefenderEventHistory.ps1')

$id = 'defender'
$category = 'security'
$commands = @(
    'Get-MpComputerStatus'
    ("Get-WinEvent -FilterHashtable @{ LogName = '$script:DefenderEventLogName'; Id = " +
    "$($script:DefenderEventIds -join ', ') }")
)

$recentDays = 30

$checkBody = {
    param([string[]]$MutedKeys)

    if (-not (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue)) {
        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity 'UNKNOWN' -Summary 'Defender cmdlets unavailable.' -Commands $commands `
            -RanSuccessfully $false `
            -ErrorMessage 'Get-MpComputerStatus not found. Is the Defender PowerShell module present?' `
            -Notes 'Module may be blocked by policy or absent on Windows Server Core.'
    } else {
        $status = Get-MpComputerStatus -ErrorAction Stop

        $passiveMode = $status.AMRunningMode -in 'Passive Mode', 'SxS Passive Mode'

        $history = Get-DefenderEventHistory
        $eventsFloor = Get-UnmutedSeverity -ReadState $history.ReadState
        $threatQueryError = $eventsFloor -eq 'OK' ? $null : "Defender event log read state '$($history.ReadState)'."
        $cutoff = (Get-Date).AddDays(-$recentDays)
        $oldestText = $history.LogOldestRecord ? ([datetime]$history.LogOldestRecord).ToString('o') : $null
        $coverageGap = $null -eq $history.LogOldestRecord -or [datetime]$history.LogOldestRecord -gt $cutoff

        $detectionItems = @(foreach ($d in $history.Detections) {
                $itemSeverity = if ($d.DetectedAt -lt $cutoff) {
                    'INFO'
                } elseif ($d.ActionSucceeded -eq $true) {
                    'WARN'
                } else {
                    'CRIT'
                }
                New-FindingItem -Kind 'detection' -Identity @($d.ThreatId, $d.Resource, $d.DetectionId) `
                    -MutedKeys $MutedKeys `
                    -Severity $itemSeverity -Title "$($d.ThreatName) at $($d.Resource)" -Fields @{
                    threat_name      = $d.ThreatName
                    resource         = $d.Resource
                    detected_at      = ([datetime]$d.DetectedAt).ToString('o')
                    action_succeeded = $d.ActionSucceeded
                }
            })
        $exclusionItems = @(foreach ($c in $history.ExclusionChanges) {
                $suspect = $c.Change -eq 'added' -and $c.Type -eq 'path' -and $c.ChangedAt -ge $cutoff -and
                -not (Test-DefenderKnownSafePath -Path $c.Value)
                New-DefenderExclusionItem -Type $c.Type -Value $c.Value -MutedKeys $MutedKeys `
                    -Severity ($suspect ? 'WARN' : 'INFO') -Title "$($c.Type) exclusion $($c.Change): $($c.Value)" `
                    -Fields @{
                    change     = $c.Change
                    changed_at = ([datetime]$c.ChangedAt).ToString('o')
                    label      = "history within log retention since $oldestText"
                }
            })
        $items = $detectionItems + $exclusionItems
        $recentThreats = @($detectionItems | Where-Object { -not $_.muted -and $_.severity -in 'WARN', 'CRIT' })
        $unremediated = @($recentThreats | Where-Object severity -EQ 'CRIT')
        $unmutedChanges = @($exclusionItems | Where-Object { -not $_.muted })
        $suspectAdds = @($unmutedChanges | Where-Object severity -EQ 'WARN')

        $severities = [System.Collections.Generic.List[string]]::new()
        $severities.Add('OK')
        $reasons = [System.Collections.Generic.List[string]]::new()

        if ($passiveMode) {
            $severities.Add('INFO')
        }

        $sigAge = $null -ne $status.AntivirusSignatureAge ? [int]$status.AntivirusSignatureAge : $null
        if ($null -ne $sigAge) {
            $sigSev = 'OK'
            if ($passiveMode) {
                if ($sigAge -gt 3) { $sigSev = 'INFO' }
            } elseif ($sigAge -gt 7) {
                $sigSev = 'CRIT'
            } elseif ($sigAge -gt 3) {
                $sigSev = 'WARN'
            }
            if ($sigSev -ne 'OK') {
                $severities.Add($sigSev)
                $reasons.Add("signature age $sigAge days")
            }
        }

        $rtp = [bool]$status.RealTimeProtectionEnabled
        if (-not $rtp -and -not $passiveMode) {
            $severities.Add('CRIT')
            $reasons.Add('real-time protection disabled')
        }

        $tamper = [bool]$status.IsTamperProtected
        if (-not $tamper) {
            $severities.Add('WARN')
            $reasons.Add('tamper protection disabled')
        }

        if (-not [bool]$status.AMServiceEnabled) {
            $severities.Add('CRIT')
            $reasons.Add('Defender service disabled')
        }

        if ($recentThreats.Count -gt 0) {
            $reasons.Add("$($recentThreats.Count) threat detection(s) in last $recentDays days, " +
                "$($unremediated.Count) without a recorded remediation")
        }
        if ($suspectAdds.Count -gt 0) {
            $reasons.Add("$($suspectAdds.Count) path exclusion(s) added in last $recentDays days outside the " +
                'known-safe list')
        }
        if ($unmutedChanges.Count -gt 0) {
            $reasons.Add("$($unmutedChanges.Count) exclusion change(s) in the event log")
        }

        $severities.Add((Get-UnmutedSeverity -Items $items))
        $severity = Get-WorstSeverity $severities
        if ($severity -in 'OK', 'INFO' -and $eventsFloor -ne 'OK') { $severity = $eventsFloor }
        if ($severity -eq 'OK' -and $coverageGap) { $severity = 'INFO' }

        $notesParts = [System.Collections.Generic.List[string]]::new()
        if ($passiveMode) {
            $notesParts.Add('Defender in passive mode (third-party AV likely active).')
        }
        if ($threatQueryError) {
            $notesParts.Add("Could not query threat history: $threatQueryError")
        }
        if ($history.SkippedRecords -gt 0) {
            $notesParts.Add("$($history.SkippedRecords) Defender event record(s) could not be parsed.")
        }
        if ($coverageGap) {
            $notesParts.Add("The Defender event log does not reach back the full $recentDays days (oldest record: " +
                "$($oldestText ?? 'unreadable')); older detections are not visible.")
        }
        $noteAppend = $notesParts.Count -gt 0 ? ($notesParts -join ' ') : $null

        $summary = $reasons.Count -gt 0 ? ('Defender: ' + ($reasons -join ', ') + '.') : 'Defender healthy.'

        $detail = @{
            signature_age_days   = $sigAge
            real_time_protection = $rtp
            tamper_protection    = $tamper
            running_mode         = $status.AMRunningMode
            am_service_enabled   = [bool]$status.AMServiceEnabled
            antispyware_enabled  = [bool]$status.AntispywareEnabled
            recent_threat_count  = $recentThreats.Count
            last_quick_scan      = $status.QuickScanEndTime ? $status.QuickScanEndTime.ToString('o') : $null
            last_full_scan       = $status.FullScanEndTime ? $status.FullScanEndTime.ToString('o') : $null
            threat_query_error   = $threatQueryError
            events_read_state    = $history.ReadState
            log_oldest_record    = $oldestText
            exclusion_change_count = $unmutedChanges.Count
            events_skipped_count = $history.SkippedRecords
            coverage_gap         = $coverageGap
            items_count          = $items.Count
            muted_count          = @($items | Where-Object muted).Count
            items                = $items
        }

        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity $severity -Summary $summary -Detail $detail -Commands $commands `
            -NeedsAdmin $false -RanSuccessfully $true `
            -Notes $noteAppend
    }
}
. (Join-Path $PSScriptRoot '..\lib\Invoke-HealthCheckEnvelope.ps1') -Id $id -Category $category `
    -Commands $commands -FailureSummary 'Defender check failed.' -Human:$Human `
    -CheckBody $checkBody -BodyArgument @{ MutedKeys = $MutedKeys }
