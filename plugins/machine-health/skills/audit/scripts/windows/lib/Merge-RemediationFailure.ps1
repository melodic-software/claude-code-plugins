#Requires -Version 7.4

function Merge-RemediationFailure {
    [CmdletBinding()]
    [OutputType([void])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $CheckResults,
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [object[]] $Attempts,
        [Parameter(Mandatory = $true)] [bool] $Elevated
    )

    foreach ($failed in @($Attempts | Where-Object { -not $_.succeeded })) {
        $finding = $CheckResults | Where-Object id -EQ $failed.finding_id | Select-Object -First 1
        if (-not $finding) { continue }
        $isRestart = $failed.id -eq 'restart-stopped-service'
        $what = $isRestart ? "Restart-StoppedService failed for $($failed.target)" : "Remediation $($failed.id) failed"
        $note = "${what}: $($failed.error ?? 'no error reported')"
        $finding.notes = $finding.notes ? "$($finding.notes); $note" : $note
        $accessDenied = $failed.PSObject.Properties['error_code']?.Value -eq 5
        $lacksElevation = $isRestart -and -not $Elevated -and $accessDenied
        if (-not $lacksElevation) { $finding.severity = 'CRIT' }
    }
}
