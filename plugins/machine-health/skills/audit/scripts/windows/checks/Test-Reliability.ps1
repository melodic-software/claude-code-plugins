#Requires -Version 7.4
<#
.SYNOPSIS
Check: Reliability Monitor stability index + recent records. Emits a CheckResult JSON on stdout.

See reference/windows/check-catalog.md#9-reliability-monitor for rubric.
#>
[CmdletBinding()]
param([switch]$Human)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\Write-HealthResult.ps1')

$id = 'reliability'
$category = 'reliability'
$commands = @(
    ('Get-CimInstance Win32_ReliabilityStabilityMetrics | Group-Object { $_.TimeGenerated.Date } | Sort-Object { ' +
    '$_.Group[0].TimeGenerated } -Descending | Select-Object -First 7 | ForEach-Object Group')
    'Get-CimInstance Win32_ReliabilityRecords | Where-Object { $_.TimeGenerated -ge (Get-Date).AddDays(-7) }'
)

$checkBody = {
    $metricDays = @()
    try {
        $metricDays = @(Get-CimInstance -ClassName Win32_ReliabilityStabilityMetrics -ErrorAction Stop |
                Group-Object { $_.TimeGenerated.Date } |
                Sort-Object { $_.Group[0].TimeGenerated } -Descending |
                Select-Object -First 7)
    } catch {
        Write-Verbose ('Test-Reliability: stability metrics query failed. ' + $_.Exception.Message)
    }

    $records = @()
    try {
        $cutoff = (Get-Date).AddDays(-7)
        $records = @(Get-CimInstance -ClassName Win32_ReliabilityRecords -ErrorAction Stop |
                Where-Object { $_.TimeGenerated -and $_.TimeGenerated -ge $cutoff })
    } catch {
        Write-Verbose ('Test-Reliability: records query failed. ' + $_.Exception.Message)
    }

    if ($metricDays.Count -eq 0 -and $records.Count -eq 0) {
        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity 'INFO' `
            -Summary 'Reliability Monitor data not populated (RAC task may be disabled).' `
            -Detail @{
            stability_days   = 0
            records_count    = 0
            stability_min_7d = $null
            stability_avg_7d = $null
        } -Commands $commands `
            -NeedsAdmin $false -RanSuccessfully $true `
            -Notes 'To enable: schtasks /Run /TN "\Microsoft\Windows\RAC\RacTask".'
    } else {
        $stabilityIndices = @($metricDays | ForEach-Object Group | Where-Object { $null -ne $_.SystemStabilityIndex } |
                ForEach-Object { [double]$_.SystemStabilityIndex })
        $stabilityMin = $null
        $stabilityAvg = $null
        if ($stabilityIndices.Count -gt 0) {
            $stabilityMin = [math]::Round(($stabilityIndices | Measure-Object -Minimum).Minimum, 2)
            $stabilityAvg = [math]::Round(($stabilityIndices | Measure-Object -Average).Average, 2)
        }

        $topEvents = @($records | Group-Object -Property SourceName, EventIdentifier |
                Sort-Object Count -Descending | Select-Object -First 5 |
                ForEach-Object {
                    $sample = $_.Group[0]
                    [pscustomobject]@{
                        source           = $sample.SourceName
                        event_identifier = [int]$sample.EventIdentifier
                        count            = $_.Count
                        product_name     = $sample.ProductName
                    }
                })

        $hardwareCrashCount = @($records | Where-Object {
                $_.SourceName -match 'hardware|disk|memory|bugcheck|kernel-power|WER-SystemErrorReporting'
            }).Count

        $repeatCrashCount = @($records |
                Where-Object { $_.SourceName -in 'Application Error', 'Application Hang' } |
                Group-Object -Property ProductName |
                Where-Object { $_.Count -ge 5 }).Count

        $avgText = if ($null -eq $stabilityAvg) { 'n/a' } else { "$stabilityAvg" }
        $severity = 'OK'
        $summary = "Stability avg $avgText / 10, $($records.Count) event(s) in 7d."
        if ($null -ne $stabilityMin -and $stabilityMin -lt 3) {
            $severity = 'CRIT'
            $summary = "Stability dropped below 3 (min $stabilityMin) in last 7d."
        } elseif ($hardwareCrashCount -gt 0) {
            $severity = 'CRIT'
            $summary = "$hardwareCrashCount hardware/driver failure record(s) in last 7d."
        } elseif ($null -ne $stabilityAvg -and $stabilityAvg -lt 7) {
            $severity = 'WARN'
            $summary = "Stability avg $stabilityAvg / 10 (threshold 7) in last 7d."
        } elseif ($repeatCrashCount -gt 0) {
            $severity = 'WARN'
            $summary = "$repeatCrashCount application(s) crashed >=5 times in last 7d."
        } elseif ($records.Count -gt 0) {
            $severity = 'INFO'
            $summary = "$($records.Count) event(s) in last 7d, stability avg $avgText."
        }

        $detail = @{
            stability_days       = $metricDays.Count
            stability_min_7d     = $stabilityMin
            stability_avg_7d     = $stabilityAvg
            records_count        = $records.Count
            hardware_crash_count = $hardwareCrashCount
            repeat_crash_count   = $repeatCrashCount
            top_events           = $topEvents
        }

        New-HealthResult -Id $id -Category $category -Os 'windows' `
            -Severity $severity -Summary $summary -Detail $detail -Commands $commands `
            -NeedsAdmin $false -RanSuccessfully $true
    }
}
. (Join-Path $PSScriptRoot '..\lib\Invoke-HealthCheckEnvelope.ps1') -Id $id -Category $category `
    -Commands $commands -FailureSummary 'Reliability check failed.' -Human:$Human `
    -CheckBody $checkBody
