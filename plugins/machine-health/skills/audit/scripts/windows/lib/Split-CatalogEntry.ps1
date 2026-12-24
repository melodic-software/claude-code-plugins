#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Assert-CatalogEntry.ps1')
. (Join-Path $PSScriptRoot 'ConvertTo-InvalidCatalogEntryResult.ps1')

function Split-CatalogEntry {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $true)] [AllowEmptyCollection()] [AllowNull()] [object[]] $Checks,
        [Parameter(Mandatory = $true)] [string] $Because
    )

    $valid = [System.Collections.Generic.List[object]]::new()
    $invalidResults = [System.Collections.Generic.List[object]]::new()
    $occupiedIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($seedEntry in $Checks) {
        if ($null -eq $seedEntry -or -not $seedEntry.PSObject.Properties['id']) { continue }
        $seedId = [string]$seedEntry.id
        if ($seedId -cmatch '^[a-z][a-z0-9-]*[a-z0-9]$') {
            [void]$occupiedIds.Add($seedId)
        }
    }
    $entryIndex = 0
    foreach ($entry in $Checks) {
        try {
            [void](Assert-CatalogEntry $entry -Because $Because)
            $valid.Add($entry)
        } catch {
            $invalidResult = ConvertTo-InvalidCatalogEntryResult `
                -Entry $entry `
                -Index $entryIndex `
                -ErrorMessage $_.Exception.Message `
                -OccupiedIds @($occupiedIds)
            $invalidResults.Add($invalidResult)
            [void]$occupiedIds.Add([string]$invalidResult.id)
        }
        $entryIndex++
    }
    return [pscustomobject]@{ Valid = $valid; InvalidResults = $invalidResults }
}
