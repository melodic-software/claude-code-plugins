#Requires -Version 7.4

<#
.SYNOPSIS
Return the run_id (ISO timestamp) of the most recent history entry in which a
given check actually ran, or $null when the tail records no such run.

.DESCRIPTION
history.jsonl lines carry a `checks_ran` array -- the ids of the checks that
produced a usable result that run (cadence-skipped, script-missing, and
failed-dispatch checks are absent, so a failed run does not defer the next one).
This is the authoritative per-check "when did it last run" signal, used by two
callers:

 - cadence-aware selection (Get-CheckSelection): a monthly check is due only when
   it has not run within the monthly interval.
 - trend annotation (Invoke-TrendAnalysis): the `trend.last_run` field.

History lines written before `checks_ran` existed simply lack the field; those
entries are treated as "did not record this check," so the check is considered
never-run from the tail's perspective (callers then run it -- the safe default).

HistoryTail is ordered oldest -> newest (Get-Content -Tail order), so the scan
walks newest-first and returns the first match.

Neutrally named: cross-OS algorithm, no Windows-specific logic.
#>

function Test-HistoryRanCheck {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)] [AllowNull()] $Entry,
        [Parameter(Mandatory = $true)] [string] $CheckId
    )

    if ($null -eq $Entry -or -not $Entry.PSObject.Properties['checks_ran']) { return $false }
    return @($Entry.checks_ran) -contains $CheckId
}

function Get-CheckLastRun {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [string] $CheckId,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $HistoryTail
    )

    for ($i = $HistoryTail.Count - 1; $i -ge 0; $i--) {
        $entry = $HistoryTail[$i]
        if ((Test-HistoryRanCheck -Entry $entry -CheckId $CheckId) -and
            $entry.PSObject.Properties['run_id'] -and $entry.run_id) {
            $runId = $entry.run_id
            # ConvertFrom-Json turns an ISO timestamp string into [datetime]; normalize back to ISO 8601:
            # https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json
            if ($runId -is [datetime]) { return ([datetimeoffset]$runId).ToString('o') }
            if ($runId -is [datetimeoffset]) { return $runId.ToString('o') }
            return "$runId"
        }
    }
    return $null
}
