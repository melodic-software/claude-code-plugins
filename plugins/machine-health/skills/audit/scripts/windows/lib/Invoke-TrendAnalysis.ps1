#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Get-CheckLastRun.ps1')

$script:TrendRule = @{
    'disk-space'         = @{ Key = 'used_pct'; Sign = 1; Raises = $true }
    'battery'            = @{ Key = 'full_capacity_pct'; Sign = -1; Raises = $true }
    'defender'           = @{ Key = 'signature_age_days'; Sign = 1; Raises = $true }
    'event-log-errors'   = @{ Key = 'total_events'; Sign = 1; Raises = $true }
    'winget-upgrades'    = @{ Key = 'upgrades_count'; Sign = 1; Raises = $true }
    'windows-update'     = @{ Key = 'pending_update_count'; Sign = 1; Raises = $true }
    'services'           = @{ Key = 'stopped_auto_count'; Sign = 1; Raises = $true }
    'drivers'            = @{ Key = 'unsigned_in_store_count'; Sign = 1; Raises = $true }
    'reliability'        = @{ Key = 'stability_min_7d'; Sign = -1; Raises = $true }
    'claude-temp-root'   = @{ Key = 'total_gb'; Sign = 1; Raises = $true }
    'environment-health' = @{ Key = 'user_path_length'; Sign = 1; Raises = $false }
    'drive-root-litter'  = @{ Key = 'residue_count'; Sign = 1; Raises = $false }
}

function Format-TrendCell {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)] $Result)

    $trend = $Result.PSObject.Properties['trend'] ? $Result.trend : $null
    if (-not $trend -or -not $trend.last_run) { return '·' }

    $value = $null
    if ($trend.delta -match ':\s*([+-]?[\d.]+(?:E[+-]?\d+)?) vs prior') { $value = $Matches[1] }
    $worse = $null -ne $value -and ([double]$value * (Get-TrendWorseningSign -CheckId $Result.id)) -gt 0

    if ($trend.adjusted_from) { return $worse ? "↑ $value" : '↑' }
    if ($null -eq $value) { return '·' }
    if ([double]$value -eq 0) { return '→' }
    return ($worse ? '↑' : '↓') + " $value"
}

function Get-TrendWorseningSign {
    [CmdletBinding()]
    [OutputType([int])]
    param([string] $CheckId)

    $rule = $script:TrendRule[$CheckId]
    return $rule ? $rule.Sign : 1
}

function Invoke-TrendAnalysis {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $CheckResults,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $HistoryTail
    )

    if ($HistoryTail.Count -eq 0) {
        return $CheckResults
    }

    $numericTypes = @([int], [long], [double], [decimal])

    foreach ($r in $CheckResults) {
        $relevantKey = Get-TrendRelevantKey -CheckId $r.id

        $lastMetric = $null
        if ($relevantKey) {
            $fullKey = "$($r.id).$relevantKey"
            foreach ($h in $HistoryTail) {
                if (-not (Test-HistoryRanCheck -Entry $h -CheckId $r.id)) { continue }
                if (-not $h.PSObject.Properties['top_metrics']) { continue }
                if ($h.top_metrics.PSObject.Properties[$fullKey]) {
                    $lastMetric = $h.top_metrics.$fullKey
                }
            }
        }

        $lastRun = Get-CheckLastRun -CheckId $r.id -HistoryTail $HistoryTail

        $deltaText = $null
        $currentValue = $null
        if ($relevantKey -and $r.detail -and $r.detail.PSObject.Properties[$relevantKey]) {
            $currentValue = $r.detail.$relevantKey
        }

        if ($null -ne $lastMetric -and $null -ne $currentValue -and
            ($numericTypes -contains $currentValue.GetType()) -and
            ($numericTypes -contains $lastMetric.GetType())) {
            $delta = $currentValue - $lastMetric
            $sign = $delta -ge 0 ? '+' : ''
            $deltaText = "$($relevantKey): $sign$delta vs prior"
        }

        $adjustedFrom = $null
        $kevProp = $r.detail ? $r.detail.PSObject.Properties['kev_match_count'] : $null
        $nameOnlyKev = $r.id -eq 'winget-upgrades' -and $kevProp -and $kevProp.Value -gt 0
        $reason = $null
        if ($r.severity -eq 'WARN') {
            if ($null -ne $deltaText -and -not $nameOnlyKev -and
                (Test-WorseningTrend -CheckId $r.id -CurrentValue $currentValue -PriorValue $lastMetric)) {
                $reason = $deltaText
            } elseif ($r.id -eq 'drivers') {
                $repeatText = Get-CodeIntegrityRepeat -Result $r -HistoryTail $HistoryTail
                if ($repeatText) { $reason = "repeat: $repeatText" }
            }
        }
        if ($reason) {
            $adjustedFrom = $r.severity
            $r.severity = 'CRIT'
            $note = "trend upgrade: $reason"
            $r.notes = $r.notes ? "$($r.notes); $note" : $note
        }

        $trend = [ordered]@{
            last_run      = $lastRun
            delta         = $deltaText
            adjusted_from = $adjustedFrom
        }

        $r | Add-Member -NotePropertyName trend -NotePropertyValue $trend -Force
    }

    return $CheckResults
}

function Get-TrendRelevantKey {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory = $true)] [string] $CheckId)

    $rule = $script:TrendRule[$CheckId]
    return $rule ? $rule.Key : $null
}

function Get-CodeIntegrityRepeat {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] $Result,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $HistoryTail
    )

    $detail = $Result.detail
    if (-not $detail) { return $null }
    $countProp = $detail.PSObject.Properties['code_integrity_event_count']
    $newestProp = $detail.PSObject.Properties['code_integrity_newest_event_unix']
    if (-not $countProp -or -not $newestProp -or $null -eq $newestProp.Value) { return $null }
    if ([long]$countProp.Value -le 0) { return $null }

    $prior = $HistoryTail | Where-Object { Test-HistoryRanCheck -Entry $_ -CheckId $Result.id } | Select-Object -Last 1
    if (-not $prior -or -not $prior.PSObject.Properties['top_metrics']) { return $null }

    $metrics = $prior.top_metrics
    $priorCount = $metrics.PSObject.Properties['drivers.code_integrity_event_count']
    $priorNewest = $metrics.PSObject.Properties['drivers.code_integrity_newest_event_unix']
    if (-not $priorCount -or -not $priorNewest -or $null -eq $priorNewest.Value) { return $null }
    if ([long]$priorCount.Value -le 0) { return $null }
    if ([long]$newestProp.Value -le [long]$priorNewest.Value) { return $null }

    return ("CodeIntegrity events in consecutive runs ($($countProp.Value) now, $($priorCount.Value) prior, newer " +
        'event since)')
}

function Test-WorseningTrend {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [string] $CheckId,
        $CurrentValue,
        $PriorValue
    )

    if ($null -eq $CurrentValue -or $null -eq $PriorValue) { return $false }

    try {
        $cur = [double]$CurrentValue
        $prev = [double]$PriorValue
    } catch {
        return $false
    }

    $rule = $script:TrendRule[$CheckId]
    if (-not $rule -or -not $rule.Raises) { return $false }
    return ($cur - $prev) * $rule.Sign -ge 5
}
