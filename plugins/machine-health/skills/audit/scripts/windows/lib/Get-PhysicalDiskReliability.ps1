#Requires -Version 7.4

function Get-PhysicalDiskReliability {
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory = $true, Position = 0)] $Disk
    )

    try {
        return $Disk | Get-StorageReliabilityCounter -ErrorAction Stop
    } catch {
        Write-Verbose "Get-PhysicalDiskReliability: no counter for '$($Disk.FriendlyName)'. $($_.Exception.Message)"
        return $null
    }
}
