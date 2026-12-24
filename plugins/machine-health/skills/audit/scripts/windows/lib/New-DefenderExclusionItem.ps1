#Requires -Version 7.4

. (Join-Path $PSScriptRoot 'New-FindingItem.ps1')

$script:DefenderExclusionCheckIds = @('defender', 'defender-exclusions')

$script:DefenderExclusionTypes = [ordered]@{ Paths = 'path'; Extensions = 'extension'; Processes = 'process' }

$script:DefenderKnownSafePaths = @(
    '*\NuGetScratch*'
    '*\node_modules*'
    '*\.dotnet*'
    '*\dotnet-install*'
    '*\.cache*'
    '*\Visual Studio\Packages*'
)

function Test-DefenderKnownSafePath {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [AllowEmptyString()] [string] $Path)
    foreach ($pattern in $script:DefenderKnownSafePaths) {
        if ($Path -like $pattern) { return $true }
    }
    return $false
}

function New-DefenderExclusionItem {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'false-positive: builds and returns an object, changes no system state.')]
    param(
        [Parameter(Mandatory)] [ValidateSet('path', 'extension', 'process')] [string] $Type,
        [Parameter(Mandatory)] [string] $Value,
        [Parameter(Mandatory)] [ValidateSet('OK', 'INFO', 'WARN', 'CRIT', 'UNKNOWN')] [string] $Severity,
        [Parameter(Mandatory)] [string] $Title,
        [AllowNull()] [AllowEmptyCollection()] [string[]] $MutedKeys = @(),
        [hashtable] $Fields = @{}
    )

    $all = @{ exclusion_type = $Type; value = $Value } + $Fields
    return New-FindingItem -Kind 'exclusion' -Identity @($Type, $Value) -MutedKeys $MutedKeys `
        -Severity $Severity -Title $Title -Fields $all
}
