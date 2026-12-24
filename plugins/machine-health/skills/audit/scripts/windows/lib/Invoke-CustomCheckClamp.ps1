#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Get-CheckLastRun.ps1')

function Invoke-CustomCheckClamp {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $CheckResults,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [string[]] $CustomIds,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $HistoryTail,
        [AllowEmptyCollection()] [string[]] $ReviewedIds = @(),
        [int] $RequiredCleanRuns = 3
    )

    if ($CustomIds.Count -eq 0) { return $CheckResults }

    foreach ($r in $CheckResults) {
        if ($CustomIds -notcontains $r.id) { continue }
        $r.PSObject.Properties.Remove('clamped_from')
        if ($r.severity -ne 'CRIT' -or $ReviewedIds -contains $r.id) { continue }

        $cleanRuns = Get-CleanRunCount -CheckId $r.id -HistoryTail $HistoryTail
        if ($cleanRuns -ge $RequiredCleanRuns) { continue }

        $r | Add-Member -NotePropertyName 'clamped_from' -NotePropertyValue $r.severity
        $r.severity = 'WARN'
        $note = ('custom check clamp: CRIT capped at WARN until it reports clean in ' +
            "$RequiredCleanRuns runs ($cleanRuns so far)")
        $r.notes = $r.notes ? "$($r.notes); $note" : $note
        if ($r.PSObject.Properties['trend'] -and $r.trend -and $r.trend.adjusted_from -eq 'WARN') {
            $r.trend.adjusted_from = $null
        }
    }

    return $CheckResults
}

function Get-CleanRunCount {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory = $true)] [string] $CheckId,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $HistoryTail
    )

    $count = 0
    foreach ($h in $HistoryTail) {
        if (-not (Test-HistoryRanCheck -Entry $h -CheckId $CheckId)) { continue }
        if (-not $h.PSObject.Properties['check_severities'] -or $null -eq $h.check_severities) { continue }
        $entry = $h.check_severities.PSObject.Properties[$CheckId]
        if ($entry -and $entry.Value -in @('OK', 'INFO')) { $count++ }
    }
    return $count
}
