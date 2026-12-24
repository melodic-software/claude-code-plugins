#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Get-CheckLastRun.ps1')

function Get-CheckSelection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Checks,
        [Parameter(Mandatory = $true)]
        [ValidateSet('weekly', 'on-demand', 'first-run')]
        [string] $RunMode,
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $HistoryTail,
        [Parameter(Mandatory = $true)]
        [datetime] $Now
    )

    $monthlyMinIntervalDays = 27

    $nowOffset = [DateTimeOffset]$Now
    $due = [System.Collections.Generic.List[object]]::new()
    $skipped = [System.Collections.Generic.List[object]]::new()

    foreach ($c in $Checks) {
        $cadence = ($c.PSObject.Properties['cadence'] -and $c.cadence) ? "$($c.cadence)" : 'weekly'

        if ($RunMode -ne 'weekly' -or $cadence -ne 'monthly') {
            $due.Add($c)
            continue
        }

        $lastRun = Get-CheckLastRun -CheckId $c.id -HistoryTail $HistoryTail
        $lastRunOffset = [DateTimeOffset]::MinValue
        if ([string]::IsNullOrWhiteSpace($lastRun) -or
            -not [DateTimeOffset]::TryParse($lastRun, [ref]$lastRunOffset)) {
            $due.Add($c)
            continue
        }

        $elapsedDays = ($nowOffset - $lastRunOffset).TotalDays
        if ($elapsedDays -ge $monthlyMinIntervalDays) {
            $due.Add($c)
        } else {
            $skipped.Add([pscustomobject]@{
                    id           = $c.id
                    cadence      = $cadence
                    last_run     = $lastRun
                    elapsed_days = [math]::Round($elapsedDays, 1)
                })
        }
    }

    return @{ due = $due.ToArray(); skipped = $skipped.ToArray() }
}
