#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Format-CheckLabel.ps1')

function Get-NonElevatedCoverage {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]] $Catalog,
        [AllowEmptyCollection()]
        [string[]] $CustomIds = @()
    )

    return @($Catalog |
            Where-Object { $_.needs_admin -eq $false } |
            ForEach-Object { Format-CheckLabel -Id ([string]$_.id) -CustomIds $CustomIds })
}
