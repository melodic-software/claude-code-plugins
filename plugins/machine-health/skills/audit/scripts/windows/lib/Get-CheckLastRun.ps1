#Requires -Version 7.4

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
