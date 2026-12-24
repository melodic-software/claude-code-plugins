#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'Write-HealthResult.ps1')

function ConvertTo-InvalidCatalogEntryResult {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory = $false)] $Entry,
        [Parameter(Mandatory = $true)] [int] $Index,
        [Parameter(Mandatory = $true)] [string] $ErrorMessage,
        [ValidateSet('windows', 'macos', 'linux')] [string] $Os = 'windows',
        [Parameter(Mandatory = $false)] [AllowEmptyCollection()] [string[]] $OccupiedIds = @()
    )

    $validCategories = @(
        'config', 'drivers', 'network', 'power', 'reliability',
        'security', 'services', 'storage', 'updates'
    )

    $id = $null
    if ($null -ne $Entry -and $null -ne $Entry.PSObject.Properties['id']) {
        $candidateId = [string]$Entry.id
        if ($candidateId -cmatch '^[a-z][a-z0-9-]*[a-z0-9]$') {
            $id = $candidateId
        }
    }
    if ($null -eq $id) {
        $id = "invalid-catalog-entry-$Index"
        $suffix = 2
        while ([array]::IndexOf(@($OccupiedIds), $id) -ge 0) {
            $id = "invalid-catalog-entry-$Index-$suffix"
            $suffix++
        }
    }

    $category = 'reliability'
    if ($null -ne $Entry -and $null -ne $Entry.PSObject.Properties['category']) {
        $candidateCategory = [string]$Entry.category
        if ($candidateCategory -in $validCategories) {
            $category = $candidateCategory
        }
    }

    $needsAdmin = $false
    if ($null -ne $Entry -and $null -ne $Entry.PSObject.Properties['needs_admin'] -and
        $Entry.needs_admin -is [bool]) {
        $needsAdmin = $Entry.needs_admin
    }

    $firstLine = ($ErrorMessage -split '\r?\n') | Select-Object -First 1
    if ([string]::IsNullOrWhiteSpace($firstLine)) {
        $firstLine = 'Assert-CatalogEntry failed'
    }
    $summary = "catalog entry invalid, check did not run: $firstLine"

    return New-HealthResult `
        -Id $id `
        -Category $category `
        -Os $Os `
        -Severity 'UNKNOWN' `
        -Summary $summary `
        -NeedsAdmin $needsAdmin `
        -RanSuccessfully $false `
        -ErrorMessage $ErrorMessage
}
