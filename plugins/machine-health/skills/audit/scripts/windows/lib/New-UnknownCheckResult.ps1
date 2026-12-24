#Requires -Version 7.4

function New-UnknownCheckResult {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'false-positive: builds an in-memory result object; changes no system state.')]
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)] $Entry,
        [Parameter(Mandatory)] [string] $Summary,
        [Parameter(Mandatory)] [string] $ErrorReason,
        [int] $DurationMs = 0,
        [AllowNull()] $Detail = $null
    )
    return [pscustomobject]@{
        id               = $Entry.id
        category         = $Entry.category
        os               = 'windows'
        ran_at           = (Get-Date).ToString('o')
        severity         = 'UNKNOWN'
        summary          = $Summary
        detail           = if ($null -eq $Detail) { @{} } else { $Detail }
        commands         = @()
        needs_admin      = [bool]$Entry.needs_admin
        ran_successfully = $false
        duration_ms      = $DurationMs
        trend            = $null
        notes            = $null
        error            = $ErrorReason
    }
}
