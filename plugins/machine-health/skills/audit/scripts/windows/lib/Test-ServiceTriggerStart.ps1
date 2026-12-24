#Requires -Version 7.4

function Test-ServiceTriggerStart {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string] $Name
    )

    try {
        $path = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name\TriggerInfo"
        return [bool](Test-Path -LiteralPath $path -ErrorAction Stop)
    } catch {
        Write-Verbose "Test-ServiceTriggerStart: registry probe failed for '$Name'. $($_.Exception.Message)"
        return $false
    }
}
