#Requires -Version 7.4

function Get-RepeatedRestart {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $HistoryTail,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [string[]] $Restarted
    )

    $previous = @($HistoryTail | Select-Object -Last 2)
    if ($previous.Count -lt 2) { return }
    foreach ($name in $Restarted) {
        $before = @($previous | Where-Object {
                $_.PSObject.Properties['restarted_services'] -and $_.restarted_services -contains $name
            })
        if ($before.Count -eq 2) { $name }
    }
}
